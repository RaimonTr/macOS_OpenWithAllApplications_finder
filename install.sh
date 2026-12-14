#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Zach; technical collaboration: ChatGPT (OpenAI).
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077
stamp() { TZ=Europe/Madrid date +'%Y-%m-%d %H:%M:%S GMT%z' | sed -E 's/([+-])0([0-9])00$/\1\2/'; }
stamp
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
usage() { printf '%s\n' 'Usage: /bin/bash install.sh [--check | --status | --help | --repair STAGING_DIRECTORY]' 'No arguments: interactive clean installation.' '--check: read-only preflight; nonzero if installation is blocked.' '--status: read-only service and file status.' '--repair: resume from a retained compatible staging directory; never replace existing files.' 'Exit codes: 0 success, 1 blocked/error, 2 registered but not running, 3 graphical domain inaccessible (--status).' ; }
mode=${1:-install}
case "$mode" in
    --help) [[ $# == 1 ]] || fail 'Unexpected arguments.'; usage; exit 0 ;;
    install) [[ $# == 0 ]] || fail 'Unexpected arguments.' ;;
    --check|--status) [[ $# == 1 ]] || fail 'Unexpected arguments.' ;;
    --repair) [[ $# == 2 ]] || fail 'Supply the retained staging directory.' ;;
    *) usage; exit 1 ;;
esac
[[ $(uname -s) == Darwin ]] || fail 'macOS required.'
[[ $(id -u) != 0 ]] || fail 'Run as your regular user, without sudo.'
[[ -n ${HOME:-} && -d "$HOME" ]] || fail 'Invalid HOME.'
label=io.github.raimontr.openwithallapplications
USER="$(id -un)"
legacy="local.${USER}.openwith-all-applications"
base=$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source_file="$base/OpenWithAllApplications.swift"
template="$base/$label.plist"
dest="$HOME/Library/Application Support/OpenWithAllApplications"
binary="$dest/OpenWithAllApplications"
agents="$HOME/Library/LaunchAgents"
logs="$HOME/Library/Logs"
plist="$agents/$label.plist"
domain="gui/$(id -u)"
exists() { [[ -e "$1" || -L "$1" ]]; }
registered() { /bin/launchctl print "$domain/$1" >/dev/null 2>&1; }
gui_available() { /bin/launchctl print "$domain" >/dev/null 2>&1; }
service_fields() {
    awk '/^[[:space:]]*(state|pid|runs|last exit code) =/ {key=$1; if ($1=="last") key="last exit code"; if (!seen[key]++) print}'
}
service_running() {
    local output
    output=$(/bin/launchctl print "$domain/$label") || return 1
    printf '%s\n' "$output" | awk '/^[[:space:]]*state = / && !seen {seen=1; running=($3=="running")} END {exit !running}'
}
status() {
    local service path output
    gui_available || { printf 'Graphical domain inaccessible: %s\n' "$domain" >&2; return 3; }
    for path in "$dest" "$binary" "$plist" "$agents/$legacy.plist" "$agents/local.openwith-all-applications.plist"; do
        if exists "$path"; then printf 'Present: %s\n' "$path"; else printf 'Absent: %s\n' "$path"; fi
    done
    for service in "$label" "$legacy" local.openwith-all-applications; do
        printf '\nService: %s\n' "$service"
        if output=$(/bin/launchctl print "$domain/$service" 2>&1); then
            printf '%s\n' "$output" | service_fields
        else
            printf 'Service query failed: %s\n' "$output"
        fi
    done
}
if [[ "$mode" == --status ]]; then status; exit 0; fi
bad=0
check() { local message=$1; shift; if "$@"; then printf 'OK: %s\n' "$message"; else printf 'BLOCKED: %s\n' "$message" >&2; bad=1; fi; }
# Invoked indirectly through check().
# shellcheck disable=SC2329
absent() { ! exists "$1"; }
# Invoked indirectly through check().
# shellcheck disable=SC2329
not_registered() { ! registered "$1"; }
# Invoked indirectly through check().
# shellcheck disable=SC2329
valid_template() { [[ $(/usr/bin/plutil -extract Label raw -o - "$template" 2>/dev/null) == "$label" ]]; }
# Invoked indirectly through check().
# shellcheck disable=SC2329
english() {
    local lang
    lang=$(defaults read -g AppleLanguages 2>/dev/null | awk 'NR==2 {gsub(/[",[:space:]]/, ""); print; exit}') || return 1
    printf 'Primary preferred language: %s\n' "$lang"
    [[ "$lang" == en || "$lang" == en-* || "$lang" == en_* ]]
}
# Invoked indirectly through check().
# shellcheck disable=SC2329
not_disabled() {
    local output
    output=$(/bin/launchctl print-disabled "$domain") || return 1
    ! printf '%s\n' "$output" | awk -v key="\"$label\"" '$1==key && ($3=="disabled" || $3=="true" || $3=="1") {found=1} END {exit !found}'
}
# Check each existing directory component; missing components are allowed.
# This is a conservative check, not protection against concurrent same-user changes.
safe_directory_chain() {
    local path=$1
    [[ "$path" == /* ]] || return 1
    while [[ "$path" != / ]]; do
        if exists "$path"; then
            [[ -d "$path" && ! -L "$path" ]] || return 1
        fi
        path=${path%/*}
        [[ -n "$path" ]] || path=/
    done
}
safe_user_directory() {
    safe_directory_chain "$1" || return 1
    if exists "$1"; then [[ -O "$1" ]] || return 1; fi
}
safe_log() {
    if exists "$1"; then [[ -f "$1" && ! -L "$1" && -O "$1" ]] || return 1; fi
}
check_paths() {
    local path
    for path in "$HOME" "$HOME/Library" "$HOME/Library/Application Support" "$HOME/Downloads" "$agents" "$logs" "$dest"; do
        safe_user_directory "$path" || return 1
    done
    for path in "$logs/OpenWithAllApplications.log" "$logs/OpenWithAllApplications.error.log"; do
        safe_log "$path" || return 1
    done
}
sha256() { shasum -a 256 < "$1" | awk '{print $1}'; }
check_hash() {
    local file=$1 manifest=$2 ownership=${3:-owned} expected actual
    [[ -f "$file" && ! -L "$file" && -f "$manifest" && ! -L "$manifest" && -O "$manifest" ]] || return 1
    [[ "$ownership" == shared || -O "$file" ]] || return 1
    expected=$(cat "$manifest") || return 1
    [[ "$expected" =~ ^[0-9a-f]{64}$ ]] || return 1
    actual=$(sha256 "$file") || return 1
    [[ "$actual" == "$expected" ]]
}
# Publish a fully written file using a same-filesystem hard link, without replacement.
# Remove only the private publication link after verification; retain recovery staging.
atomic_publish() {
    local source=$1 target=$2 mode_bits=$3 temporary
    ! exists "$target" || return 1
    temporary=$(mktemp -d "${target%/*}/.openwith-stage.XXXXXXXX") || return 1
    printf 'Publication staging: %s\n' "$temporary"
    cat "$source" > "$temporary/payload" || return 1
    chmod "$mode_bits" "$temporary/payload" || return 1
    cmp "$source" "$temporary/payload" || return 1
    ln -h "$temporary/payload" "$target" || return 1
    [[ -f "$target" && ! -L "$target" && "$target" -ef "$temporary/payload" ]] || return 1
    unlink "$temporary/payload" || return 1
    rmdir "$temporary" || return 1
    [[ -f "$target" && ! -L "$target" ]] || return 1
    cmp "$source" "$target" || return 1
}
# Invoked indirectly through check().
# shellcheck disable=SC2329
regular_file() { [[ -f "$1" && ! -L "$1" ]]; }
arch=$(uname -m)
printf 'macOS: %s | Architecture: %s\nDestination: %s\nLaunchAgent: %s\n' "$(sw_vers -productVersion)" "$arch" "$dest" "$plist"
check 'Swift source is a regular non-symlink file' regular_file "$source_file"
check 'PLIST template is a regular non-symlink file' regular_file "$template"
check 'Developer tools configured' /usr/bin/xcode-select -p
check 'Swift compiler available' /usr/bin/xcrun --find swiftc
check 'PLIST syntax' /usr/bin/plutil -lint "$template"
check 'Template label' valid_template
check 'Graphical login domain' gui_available
check 'Safe installation and log paths' check_paths
if registered "$label"; then printf 'Public service already registered.\n'; fi
check 'Public service not explicitly disabled' not_disabled
check 'Primary preferred language is English (required by current Swift matching)' english
for path in "$agents/$legacy.plist" "$agents/local.openwith-all-applications.plist"; do check "No legacy path: $path" absent "$path"; done
for service in "$legacy" local.openwith-all-applications; do check "No legacy service: $service" not_registered "$service"; done
if [[ "$mode" != --repair ]]; then
    check "No existing installation directory: $dest" absent "$dest"
    check "No existing public PLIST: $plist" absent "$plist"
    check 'Public service not registered' not_registered "$label"
fi
[[ $bad == 0 ]] || fail 'Preflight blocked. No installation performed.'
if [[ "$mode" == --check ]]; then printf 'Preflight passed. No installation performed.\n'; exit 0; fi
validate_binary() {
    local description architectures signature
    [[ -f "$1" && ! -L "$1" && -x "$1" ]] || return 1
    description=$(file -b "$1") || return 1
    [[ "$description" == *Mach-O* && "$description" == *executable* ]] || return 1
    architectures=$(/usr/bin/lipo -archs "$1") || return 1
    [[ " $architectures " == *" $arch "* ]] || return 1
    /usr/bin/codesign --verify --strict "$1" || return 1
    signature=$(LC_ALL=C /usr/bin/codesign --display --verbose=2 "$1" 2>&1) || return 1
    printf '%s\n' "$signature" | awk '/^CodeDirectory / && /flags=0x[0-9a-fA-F]+\([^)]*\)/ {flags=$0; sub(/^.*flags=0x[0-9a-fA-F]+\(/,"",flags); sub(/\).*$/,"",flags); n=split(flags,a,","); for(i=1;i<=n;i++) if(a[i]=="runtime") found=1} END {exit !found}'
}
confirm() { local answer; printf '%s [y/N] ' "$1"; read -r answer || fail 'No confirmation.'; [[ "$answer" == y || "$answer" == Y ]] || fail 'Cancelled.'; }
make_plist() {
    local output=$1
    (set -C; cat "$template" > "$output")
    /usr/bin/plutil -replace ProgramArguments -json "[]" "$output"
    /usr/bin/plutil -insert ProgramArguments.0 -string "$binary" "$output"
    /usr/bin/plutil -replace StandardOutPath -string "$logs/OpenWithAllApplications.log" "$output"
    /usr/bin/plutil -replace StandardErrorPath -string "$logs/OpenWithAllApplications.error.log" "$output"
    /usr/bin/plutil -lint "$output"
}
if [[ "$mode" == --repair ]]; then
    [[ -d "$2" && ! -L "$2" && -O "$2" ]] || fail 'Invalid staging directory.'
    stage=$(cd -P -- "$2" && pwd)
    safe_directory_chain "$stage" || fail 'Unsafe staging path.'
    [[ -f "$stage/source.sha256" && ! -L "$stage/source.sha256" ]] || fail 'Missing staging source hash.'
    check_hash "$source_file" "$stage/source.sha256" shared || fail 'Source changed since staging; manual review required.'
    check_hash "$stage/OpenWithAllApplications" "$stage/binary.sha256" || fail 'Staged executable hash mismatch or missing manifest.'
    check_hash "$stage/$label.plist" "$stage/plist.sha256" || fail 'Staged PLIST hash mismatch or missing manifest.'
    validate_binary "$stage/OpenWithAllApplications" || fail 'Invalid staged executable.'
    [[ -f "$stage/$label.plist" && ! -L "$stage/$label.plist" ]] || fail 'Missing staged PLIST.'
    # Compare against a freshly rendered template without writing into the old staging directory.
    confirm 'Resume using the reviewed staging directory, creating only missing files?'
else
    confirm 'Compile and install this user LaunchAgent?'
fi
mkdir -p "$HOME/Downloads"
audit=$(mktemp -d "$HOME/Downloads/OpenWithAllApplications-install.XXXXXXXX")
printf 'Audit directory: %s\n' "$audit"
exec > >(tee -a "$audit/install.log") 2>&1
stamp
trap 'printf "Stopped at line %s. Audit directory retained: %s\n" "$LINENO" "$audit" >&2' ERR
if [[ "$mode" == --repair ]]; then
    make_plist "$audit/$label.plist"
    cmp "$stage/$label.plist" "$audit/$label.plist" || fail 'Staged PLIST differs from current template and paths.'
else
    stage=$audit
    sha256 "$source_file" > "$stage/source.sha256"
    /usr/bin/xcrun swiftc -O -framework AppKit -framework ApplicationServices "$source_file" -o "$stage/OpenWithAllApplications"
    /usr/bin/codesign --force --sign - --options runtime "$stage/OpenWithAllApplications"
    validate_binary "$stage/OpenWithAllApplications" || fail 'Compiled executable format, architecture, signature or hardened runtime mismatch.'
    make_plist "$stage/$label.plist"
    sha256 "$stage/OpenWithAllApplications" > "$stage/binary.sha256"
    sha256 "$stage/$label.plist" > "$stage/plist.sha256"
fi
printf 'Recovery staging directory: %s\n' "$stage"
check_paths || fail 'Unsafe installation paths.'
check_hash "$source_file" "$stage/source.sha256" shared || fail 'Source hash mismatch.'
check_hash "$stage/OpenWithAllApplications" "$stage/binary.sha256" || fail 'Binary hash mismatch.'
check_hash "$stage/$label.plist" "$stage/plist.sha256" || fail 'PLIST hash mismatch.'
# Refuse symlinks and mismatched existing files; do not overwrite or chmod existing files.
if exists "$dest"; then [[ "$mode" == --repair && -d "$dest" && ! -L "$dest" && -O "$dest" ]] || fail 'Unsafe or existing destination directory.'; fi
if exists "$binary"; then [[ "$mode" == --repair && -f "$binary" && ! -L "$binary" && -O "$binary" ]] || fail "Existing file is unsafe."; cmp "$stage/OpenWithAllApplications" "$binary" || fail 'Existing executable differs or is unsafe.'; validate_binary "$binary" || fail 'Existing executable invalid.'; fi
if exists "$plist"; then [[ "$mode" == --repair && -f "$plist" && ! -L "$plist" && -O "$plist" ]] || fail "Existing file is unsafe."; cmp "$stage/$label.plist" "$plist" || fail 'Existing PLIST differs or is unsafe.'; fi
if registered "$label"; then
    [[ "$mode" == --repair && -f "$binary" && -f "$plist" ]] || fail 'Service registered with incomplete files; manual review required.'
    printf 'Service already registered; installed files unchanged. Audit directory retained.\n'; status; if service_running; then exit 0; else exit 2; fi
fi
mkdir -p "$agents" "$logs"
if ! exists "$dest"; then mkdir "$dest"; fi
if ! exists "$binary"; then atomic_publish "$stage/OpenWithAllApplications" "$binary" 700 || fail 'Executable publication failed.'; fi
if ! exists "$plist"; then atomic_publish "$stage/$label.plist" "$plist" 600 || fail 'PLIST publication failed.'; fi
cmp "$stage/OpenWithAllApplications" "$binary"
cmp "$stage/$label.plist" "$plist"
/usr/bin/plutil -lint "$plist"
shasum -a 256 "$source_file" "$binary" "$plist"
if /usr/bin/xattr -p com.apple.quarantine "$plist" >/dev/null 2>&1; then fail 'PLIST quarantined; no attribute removed automatically.'; fi
/bin/launchctl bootstrap "$domain" "$plist"
sleep 2
status
result=0
if service_running; then
    printf 'Service running. Functional verification still required.\n'
else
    printf 'Service registered but not running. Inspect the activity log and accessibility permission.\n'
    result=2
fi
printf 'Authorize the executable in System Settings > Privacy & Security > Accessibility (Device Control and Data Access on tested macOS 27).\nExecutable: %s\n' "$binary"
printf 'Then run: launchctl kickstart "%s/%s"\nActivity log: %s/OpenWithAllApplications.log\n' "$domain" "$label" "$logs"
exit "$result"

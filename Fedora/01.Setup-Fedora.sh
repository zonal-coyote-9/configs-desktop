#!/usr/bin/env bash

# Script Name: Setup-Fedora.sh
# Description: Installs apps and settings for Fedora Workstation (GNOME)
# Author: Tsull
# Date: 04-11-2025
# Version: 1.1 (fixed several bugs from 1.0 - see CHANGELOG below)
# Usage: ./01.Setup-Fedora.sh --run | --machine-name NAME | --install-all | --report
#        (run as your normal user - it sudos internally; no options shows help)
#        --run                run setup, asking for anything not given on the command line
#        --machine-name NAME  hostname to set (asked for if omitted)
#        --install-all        skip the app menus and install every app in every category
#        --report             compare this machine with what setup would do, changing nothing
# Notes: Always seeking to improve. Safe to re-run - every step checks
#        whether it already applied before doing anything.
#
# CHANGELOG (1.0 -> 1.1):
#   - The reboot-check if/else was never closed with `fi`, so the entire
#     rest of the script (everything past the reboot check) lived inside
#     the else branch and the file didn't parse at all (bash refused to
#     run any of it: "syntax error: unexpected end of file").
#   - `needs-restarting -r` exit codes are inverted from what the old
#     if/else assumed: it exits 0 when NO reboot is needed and 1 when one
#     IS needed. The old logic had "reboot now" and "no reboot needed"
#     backwards.
#   - `dnf group upgrade core -y` only upgrades the "core" package group,
#     not the whole system, despite the comment saying "update everything".
#     Changed to `dnf upgrade --refresh -y`.
#   - Most `flatpak install` calls were missing `-y` and/or the `flathub`
#     remote name, so they'd sit waiting for interactive confirmation on a
#     "non-interactive" setup script. Consolidated into one batched,
#     non-interactive install.
#   - `$PTYXIS_PROFILE` was referenced but never set anywhere, so the
#     opacity tweak always failed. Now discovered via gsettings.
#   - `gnome-extensions-cli install 307` duplicated the line above it (307
#     IS Dash to Dock's extensions.gnome.org ID) - installed the same
#     extension twice. Removed the duplicate.
#   - `pip3 install gnome-extensions-cli` fails on current Fedora
#     ("externally-managed-environment"). Switched to pipx, the method the
#     project itself recommends.
#   - Added idempotency checks throughout (repo/font/package "already
#     present" guards, `pactl` module check, `rm -f`) and a single sudo
#     keep-alive so you're not prompted for your password a dozen times.
#   - Added a guard so this refuses to run as root/sudo directly, since
#     several steps (gsettings, flatpak, pipx) are meant to run as your
#     normal user and would otherwise land in root's profile instead.

set -uo pipefail

log() { echo "[$1] $2"; }

print_usage() {
    echo "Usage: ./01.Setup-Fedora.sh --run | --machine-name NAME | --install-all"
    echo "  --run                Run setup, asking for anything not given on the command line."
    echo "  --machine-name NAME  Hostname to set. Asked for if omitted."
    echo "  --install-all        Skip the app menus and install every app in every category."
    echo "  --report             Compare this machine with what setup would do (every app in"
    echo "                       the catalog), without changing anything or asking for sudo."
    echo "                       Add --machine-name to check a specific hostname."
    echo "  -h, --help           Show this help. Running with no options also shows it."
}

if [[ $# -eq 0 ]]; then
    print_usage
    exit 0
fi

INSTALL_ALL=0
MACHINE_NAME=""
REPORT=0
# Accept PowerShell-style switches too, so the same ones work on every platform:
# -InstallAll, -installall and --Install-All all mean --install-all.
SWITCHES=(--run --report --install-all --machine-name --help)
args=()
for arg in "$@"; do
    if [[ "$arg" == -* ]]; then
        key="${arg//-/}"
        for switch in "${SWITCHES[@]}"; do
            [[ "${key,,}" == "${switch//-/}" ]] && arg="$switch"
        done
    fi
    args+=("$arg")
done
set -- "${args[@]}"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --run) ;;
        --report) REPORT=1 ;;
        --install-all) INSTALL_ALL=1 ;;
        --machine-name)
            if [[ -z "${2:-}" ]]; then
                echo "$1 needs a value, e.g. $1 my-laptop" >&2
                exit 1
            fi
            MACHINE_NAME="$2"; shift ;;
        -h|--help) print_usage; exit 0 ;;
        *) echo "Unknown option: $1 (run with --help)" >&2; exit 1 ;;
    esac
    shift
done

#region App catalog and package lists
# Each entry is "Name|kind|id", where kind is:
#   flatpak - installed from Flathub
#   dnf     - installed from the Fedora/RPM Fusion repos
#   vscode  - Microsoft's own VS Code repo (added on demand)
#   claudecode - Anthropic's official Claude Code installer (installs to ~/.local)
#   weblink - an app-grid launcher that opens the given URL in your browser, for
#             services with no official Linux desktop app
#   osquery - osquery's own repo (added on demand)
#   msrepo  - space-separated packages from Microsoft's Fedora repo (added on demand)
#   uv      - Python command-line tool installed with uv, from PyPI unless the id is
#             "name @ git+URL"
#   github  - standalone program from a GitHub release (see github_tool_info)
#   zimmerman / networkminer - downloaded from their authors' sites
cat_comms=(
    "Discord|flatpak|com.discordapp.Discord"
    "Slack|flatpak|com.slack.Slack"
    "Signal|flatpak|org.signal.Signal"
    "BlueBubbles|flatpak|app.bluebubbles.BlueBubbles"
)
cat_media=(
    "Spotify|flatpak|com.spotify.Client"
    "VLC|flatpak|org.videolan.VLC"
    "Jellyfin Media Player|flatpak|org.jellyfin.JellyfinDesktop"
    "yt-dlp|dnf|yt-dlp"
)
cat_office=(
    "ONLYOFFICE|flatpak|org.onlyoffice.desktopeditors"
    "Evolution (mail/calendar)|flatpak|org.gnome.Evolution"
    "Obsidian|flatpak|md.obsidian.Obsidian"
)
cat_utilities=(
    "Fastfetch|dnf|fastfetch"
    "Wireshark|dnf|wireshark"
    "Remmina (RDP client - counterpart to Windows App)|flatpak|org.remmina.Remmina"
    "Raspberry Pi Imager|flatpak|org.raspberrypi.rpi-imager"
    "Mission Center|flatpak|io.missioncenter.MissionCenter"
    "Gear Lever (AppImages)|flatpak|it.mijorus.gearlever"
    "Extension Manager|flatpak|com.mattjakeman.ExtensionManager"
    # This repo's own Functions folder. The GitHub address matters: the name alone would be
    # looked up on PyPI, where it isn't ours.
    "Functions tools (genpass, genuser, group-downloads...)|uv|desktop-functions @ git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions"
)
# Proton Drive has no Linux sync app yet (Proton says one is in development), so it's a
# launcher for the web app until then. The OneDrive client is the community-maintained
# one from Fedora's repos (abraunegg/onedrive) - Microsoft doesn't make one for Linux.
cat_cloud=(
    "Proton Drive (web app launcher)|weblink|https://drive.proton.me"
    "OneDrive (community client from Fedora's repos)|dnf|onedrive"
)
cat_dev=(
    "Visual Studio Code|vscode|code"
    "Azure CLI|dnf|azure-cli"
)
# NOTE: com.adobe.Reader wraps Adobe's own Linux binary, which Adobe abandoned
# around 2013 (last release 9.5.5) - the Flathub packaging is current, but the
# app itself hasn't been patched in over a decade. Consider Papers/Evince
# (already installed with GNOME) if that matters to you.
cat_creative=(
    "Adobe Acrobat Reader|flatpak|com.adobe.Reader"
    "draw.io|flatpak|com.jgraph.drawio.desktop"
)
# Neither Claude nor ChatGPT has an official Linux desktop app (Flathub only has
# third-party wrappers, which you'd be signing your accounts into), so those two
# are launchers for the official web apps instead. Claude Code is the real CLI.
cat_ai=(
    "Claude (web app launcher)|weblink|https://claude.ai"
    "Claude Code|claudecode|claude"
    "ChatGPT (web app launcher)|weblink|https://chatgpt.com"
)
cat_others=(
    "Steam|flatpak|com.valvesoftware.Steam"
    "Bambu Studio|flatpak|com.bambulab.BambuStudio"
)
# Same tools as the Mac and Windows scripts where they exist, otherwise the closest
# equivalent. Wireshark is in Utilities.
cat_ir=(
    "Velociraptor (evidence collection and hunting)|github|Velocidex/velociraptor"
    "osquery (query system state with SQL)|osquery|osquery"
    "Volatility 3 (memory forensics)|uv|volatility3"
    "YARA (match files against malware rules)|dnf|yara"
    "capa (identify what a program can do)|github|mandiant/capa"
    "oletools (malicious Office files)|uv|oletools"
    "Cutter (reverse engineering)|flatpak|re.rizin.cutter"
    "ClamAV (malware scanner)|dnf|clamav"
    "ExifTool (file metadata)|dnf|perl-Image-ExifTool"
    "Nmap (network discovery)|dnf|nmap"
    "The Sleuth Kit (disk forensics)|dnf|sleuthkit"
    "chkrootkit (rootkit checks)|dnf|chkrootkit"
    "Sysinternals for Linux (all available)|msrepo|procdump procmon sysmonforlinux"
    "Eric Zimmerman's tools (command-line ones)|zimmerman|ericzimmermanstools.com"
    "NetworkMiner (network forensics)|networkminer|netresec.com"
)
category_names=("Comms" "Media" "Office Apps" "Utilities" "Cloud Storage" "Dev" "Creative" "Others" "AI" "Incident Response")
category_arrays=(cat_comms cat_media cat_office cat_utilities cat_cloud cat_dev cat_creative cat_others cat_ai cat_ir)

# Tools that aren't in a repo: downloaded to IR_TOOLS_DIR, with commands in BIN_DIR.
IR_TOOLS_DIR="$HOME/.local/share/ir-tools"
BIN_DIR="$HOME/.local/bin"

# Prints "command release-file-pattern" for a github entry on this machine's processor.
github_tool_info() {
    local arm=0
    [[ "$(uname -m)" == "aarch64" ]] && arm=1
    case "$1" in
        Velocidex/velociraptor) [[ $arm -eq 1 ]] && echo 'velociraptor -linux-arm64\.gz$' || echo 'velociraptor -linux-amd64\.gz$' ;;
        mandiant/capa) [[ $arm -eq 1 ]] && echo 'capa -linux-arm64\.zip$' || echo 'capa -v[0-9.]+-linux\.zip$' ;;
    esac
}

# Installed on every machine, whatever apps are picked. Shared by the install steps
# below and --report, so the two can't drift apart. Quoted globs are passed to dnf as
# patterns.
base_packages=(git p7zip p7zip-plugins unrar)
font_packages=(curl cabextract xorg-x11-font-utils fontconfig)
fuse_packages=(fuse fuse-libs)
amd_packages=(mesa-dri-drivers mesa-vulkan-drivers vulkan-loader mesa-libGLU)
amd_freeworld_packages=(mesa-va-drivers-freeworld mesa-vdpau-drivers-freeworld)
ffmpeg_packages=(ffmpeg-libs libva libva-utils)
gstreamer_packages=(
    "gstreamer1-plugins-bad-*"
    "gstreamer1-plugins-good-*"
    gstreamer1-plugins-base
    gstreamer1-plugin-openh264
    gstreamer1-libav
    "lame*"
)
dnf_groups=(multimedia sound-and-video)
gnome_packages=(gnome-tweaks pipx python3-gobject python3-dbus)
gnome_extensions=(
    background-logo@fedorahosted.org
    Bluetooth-Battery-Meter@maniacx.github.com
    blur-my-shell@aunetx
    dash-to-panel@jderose9.github.com
    just-perfection-desktop@just-perfection
)
#endregion

#region Setup / safety
if [[ $EUID -eq 0 ]]; then
    echo "Run this as your normal user, not as root/sudo directly." >&2
    echo "It calls sudo itself for the specific steps that need it -" >&2
    echo "running the whole script as root would install GNOME/flatpak/pipx" >&2
    echo "settings into root's profile instead of yours." >&2
    exit 1
fi

if ! command -v dnf >/dev/null 2>&1; then
    echo "dnf not found - this script is written for Fedora." >&2
    exit 1
fi
#endregion

#region Report (read-only - compares this machine with what setup would do)
# There are no menus in a report, so the apps checked are the whole catalog (what
# --install-all installs).
if [[ $REPORT -eq 1 ]]; then
    REPORT_ROWS=()
    # report_row CATEGORY SETTING EXPECTED FOUND [OK] - OK (1/0) overrides EXPECTED == FOUND.
    report_row() {
        local ok="${5:-}"
        [[ -z "$ok" ]] && { [[ "$3" == "$4" ]] && ok=1 || ok=0; }
        REPORT_ROWS+=("$1"$'\t'"$2"$'\t'"$3"$'\t'"$4"$'\t'"$([[ $ok -eq 1 ]] && echo OK || echo MISMATCH)")
    }
    # Missing packages from a list (quoted globs are matched against installed names).
    missing_packages() {
        local pkg missing=()
        for pkg in "$@"; do
            if [[ "$pkg" == *"*"* ]]; then
                [[ -n "$(rpm -qa "$pkg" 2>/dev/null)" ]] || missing+=("$pkg")
            else
                rpm -q "$pkg" >/dev/null 2>&1 || missing+=("$pkg")
            fi
        done
        echo "${missing[*]}"
    }
    report_packages() {
        local category="$1" label="$2" missing
        shift 2
        missing=$(missing_packages "$@")
        report_row "$category" "$label" "installed" "$([[ -z "$missing" ]] && echo installed || echo "missing: $missing")"
    }
    installed() { [[ $1 -eq 0 ]] && echo installed || echo missing; }

    # Hostname
    pretty=$(hostnamectl --pretty 2>/dev/null); static=$(hostnamectl --static 2>/dev/null)
    if [[ -n "$MACHINE_NAME" ]]; then
        slug=$(echo "$MACHINE_NAME" | tr '[:upper:]' '[:lower:]' | tr -d "'" | tr -cs 'a-z0-9' '-' | sed -E 's/^-+//; s/-+$//')
        report_row "Hostname" "Pretty name" "$MACHINE_NAME" "${pretty:-(not set)}"
        report_row "Hostname" "Static name" "$slug" "${static:-(not set)}"
    else
        case "$static" in fedora|localhost|localhost-live|localhost.localdomain|"") ok=0 ;; *) ok=1 ;; esac
        report_row "Hostname" "Static name" "a name you chose (not Fedora's default)" "${static:-(not set)}" "$ok"
    fi

    # Repos and system packages
    rpm -q rpmfusion-free-release >/dev/null 2>&1; report_row "Repos" "RPM Fusion free" "installed" "$(installed $?)"
    rpm -q rpmfusion-nonfree-release >/dev/null 2>&1; report_row "Repos" "RPM Fusion nonfree" "installed" "$(installed $?)"
    echo "Checking for updates (this can take a minute)..."
    out=$(dnf check-update -q 2>/dev/null); rc=$?
    if [[ $rc -eq 0 || $rc -eq 100 ]]; then
        report_row "Update" "Pending package updates" "0" "$(grep -cE '^\S+\.\S+\s+\S+\s+\S+' <<< "$out" || true)"
    else
        report_row "Update" "Pending package updates" "0" "check failed"
    fi
    command -v needs-restarting >/dev/null 2>&1; report_row "Update" "needs-restarting (dnf-utils)" "installed" "$(installed $?)"

    # Flatpak remotes
    remotes=$(flatpak remote-list --columns=name 2>/dev/null)
    grep -qx flathub <<< "$remotes"; report_row "Flatpak" "Flathub remote" "added" "$([[ $? -eq 0 ]] && echo added || echo missing)"
    grep -qx fedora <<< "$remotes"; report_row "Flatpak" "Fedora's limited remote" "removed" "$([[ $? -eq 0 ]] && echo present || echo removed)"

    # Apps
    flatpaks=$(flatpak list --app --columns=application 2>/dev/null)
    uv_tools=$(uv tool list 2>/dev/null)
    for i in "${!category_names[@]}"; do
        apps_ref="${category_arrays[$i]}[@]"
        for entry in "${!apps_ref}"; do
            IFS='|' read -r name kind id <<< "$entry"
            case "$kind" in
                flatpak) grep -qx "$id" <<< "$flatpaks" ;;
                dnf) rpm -q "$id" >/dev/null 2>&1 ;;
                vscode) rpm -q code >/dev/null 2>&1 ;;
                osquery) rpm -q osquery >/dev/null 2>&1 ;;
                msrepo) read -ra pkgs <<< "$id"; rpm -q "${pkgs[@]}" >/dev/null 2>&1 ;;
                uv) grep -q "^${id%% *} " <<< "$uv_tools" ;;
                github) read -r tool_command _ <<< "$(github_tool_info "$id")"; [[ -x "$BIN_DIR/$tool_command" ]] ;;
                zimmerman) [[ -d "$IR_TOOLS_DIR/zimmerman" ]] ;;
                networkminer) [[ -f "$IR_TOOLS_DIR/NetworkMiner/NetworkMiner.exe" ]] ;;
                claudecode) command -v claude >/dev/null 2>&1 || [[ -x "$HOME/.local/bin/claude" ]] ;;
                weblink)
                    app_name="${name%% (*}"
                    slug=$(echo "$app_name" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-' | sed -E 's/^-+//; s/-+$//')
                    [[ -f "$HOME/.local/share/applications/$slug-web.desktop" ]] ;;
            esac
            report_row "${category_names[$i]}" "$name" "installed" "$(installed $?)"
        done
    done
    if rpm -q wireshark >/dev/null 2>&1; then
        id -nG "$USER" | grep -qw wireshark
        report_row "Utilities" "$USER in the wireshark group" "yes" "$([[ $? -eq 0 ]] && echo yes || echo no)"
    fi

    # Always-installed packages
    report_packages "Packages" "CLI and archive tools" "${base_packages[@]}"
    report_packages "Packages" "Font tools + Microsoft core fonts" "${font_packages[@]}" msttcore-fonts-installer
    report_packages "Packages" "AppImage support (FUSE)" "${fuse_packages[@]}"
    report_packages "Packages" "AMD drivers + video acceleration" "${amd_packages[@]}" "${amd_freeworld_packages[@]}"
    report_packages "Codecs" "Full ffmpeg (RPM Fusion)" ffmpeg "${ffmpeg_packages[@]}"
    rpm -q ffmpeg-free >/dev/null 2>&1; report_row "Codecs" "ffmpeg-free (replaced by ffmpeg)" "removed" "$([[ $? -eq 0 ]] && echo installed || echo removed)"
    report_packages "Codecs" "GStreamer plugins" "${gstreamer_packages[@]}"
    groups_installed=$(dnf group list --installed 2>/dev/null)
    for group in "${dnf_groups[@]}"; do
        grep -qw -- "$group" <<< "$groups_installed"
        report_row "Codecs" "dnf group '$group'" "installed" "$(installed $?)"
    done

    # GNOME
    report_packages "GNOME" "GNOME Tweaks + pipx" "${gnome_packages[@]}"
    PATH="$HOME/.local/bin:$PATH" command -v gnome-extensions-cli >/dev/null 2>&1
    report_row "GNOME" "gnome-extensions-cli (pipx)" "installed" "$(installed $?)"
    if command -v gnome-extensions >/dev/null 2>&1; then
        extensions=$(gnome-extensions list 2>/dev/null)
        for extension in "${gnome_extensions[@]}"; do
            grep -qx "$extension" <<< "$extensions"
            report_row "GNOME" "Extension $extension" "installed" "$(installed $?)"
        done
    fi

    echo
    {
        printf 'Category\tSetting\tExpected\tFound\tStatus\n'
        printf '%s\n' "${REPORT_ROWS[@]}"
    } | column -t -s $'\t'
    mismatches=0
    for row in "${REPORT_ROWS[@]}"; do
        IFS=$'\t' read -r cat setting expected found status <<< "$row"
        if [[ "$status" == "MISMATCH" ]]; then
            mismatches=$((mismatches + 1))
            [[ $mismatches -eq 1 ]] && echo
            echo " - [$cat] $setting: expected '$expected', found '$found'"
        fi
    done
    echo
    if [[ $mismatches -gt 0 ]]; then echo "$mismatches item(s) would change."; else echo "Everything already matches."; fi
    exit 0
fi
#endregion

#region sudo keep-alive

# One password prompt up front, then keep sudo alive in the background for
# the rest of the run instead of prompting repeatedly.
sudo -v
(
    while true; do
        sleep 60
        kill -0 "$$" 2>/dev/null || exit
        sudo -n true 2>/dev/null
    done
) &
SUDO_KEEPALIVE_PID=$!
trap '[[ -n "${SUDO_KEEPALIVE_PID:-}" ]] && kill "$SUDO_KEEPALIVE_PID" 2>/dev/null' EXIT

# Does this session have a running GNOME desktop (needed for
# gnome-extensions-cli later)? Falls back gracefully if run headlessly.
HAVE_DESKTOP_SESSION=0
if [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" || -n "${XDG_CURRENT_DESKTOP:-}" ]]; then
    HAVE_DESKTOP_SESSION=1
fi
#endregion

#region Hostname
machname="$MACHINE_NAME"
[[ -z "$machname" ]] && read -rp "Enter machine name: " machname
# The static hostname has stricter rules than the pretty one (no spaces,
# apostrophes, etc.), so derive a safe slug from whatever was typed instead
# of feeding the raw string to both.
make_static_name() { echo "$1" | tr '[:upper:]' '[:lower:]' | tr -d "'" | tr -cs 'a-z0-9' '-' | sed -E 's/^-+//; s/-+$//'; }
static_name=$(make_static_name "$machname")
while [[ -z "$static_name" ]]; do
    read -rp "Machine name needs at least one letter or digit - enter machine name: " machname
    static_name=$(make_static_name "$machname")
done
sudo hostnamectl set-hostname --pretty "$machname"
sudo hostnamectl set-hostname --static "$static_name"
log "Hostname" "Pretty='$machname' Static='$static_name'"
#endregion

#region Repo setup + system upgrade
log "Repos" "Adding RPM Fusion free/nonfree if not already present..."
rpm -q rpmfusion-free-release >/dev/null 2>&1 || \
    sudo dnf install -y "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm"
rpm -q rpmfusion-nonfree-release >/dev/null 2>&1 || \
    sudo dnf install -y "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm"

log "Update" "Upgrading the whole system (dnf upgrade --refresh)..."
sudo dnf upgrade --refresh -y

# needs-restarting (from dnf-utils) isn't installed on a stock Fedora
# Workstation image. Without this, the command below fails with "command
# not found" (exit 127), which the reboot check below can't distinguish
# from "reboot needed" (exit 1) - so it would reboot on every single run,
# every time, before ever reaching the app installs.
command -v needs-restarting >/dev/null 2>&1 || sudo dnf install -y dnf-utils

# needs-restarting -r exit codes are the opposite of what you'd guess:
#   0 = reboot NOT needed, 1 = reboot IS needed.
if needs-restarting -r >/dev/null 2>&1; then
    log "Reboot" "Not needed - continuing."
else
    log "Reboot" "Required (kernel/core packages were updated)."
    echo "Rebooting in 10 seconds - Ctrl+C to cancel."
    echo "Re-run this script after rebooting to continue with app installs (every step above is safe to skip on the next run)."
    sleep 10
    sudo reboot
    exit 0
fi
#endregion

#region App selection
# Same categories, menu and keys as Setup-Windows.ps1 (and 01.Setup-Mac.py), so an
# app lives in the same menu on every platform. Asked here - after the reboot
# check above - so a fresh install that reboots mid-setup only asks once, and
# everything after this runs unattended. The catalog itself is near the top.
selected_apps=()

# Appends the chosen entries of the array named $2 to selected_apps.
# Returns 1 if the user chose to quit.
show_category_menu() {
    local category="$1"
    local -n apps="$2"
    local i selection token name id
    local -a tokens

    echo
    echo "=== $category ==="
    echo "Select apps to install for this category."
    echo "  A = all apps"
    echo "  S = skip this category"
    echo "  Q = quit"
    for i in "${!apps[@]}"; do
        IFS='|' read -r name _ id <<< "${apps[$i]}"
        echo "  $((i + 1)). $name ($id)"
    done

    read -rp "Enter selection (for example: 1,3 or A): " selection
    selection=$(echo "$selection" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')
    case "$selection" in
        ""|s|skip) return 0 ;;
        a|all) selected_apps+=("${apps[@]}"); return 0 ;;
        q|quit) return 1 ;;
    esac

    IFS=',' read -ra tokens <<< "$selection"
    for token in "${tokens[@]}"; do
        [[ -z "$token" ]] && continue
        if [[ "$token" =~ ^[0-9]+$ ]] && (( 10#$token >= 1 && 10#$token <= ${#apps[@]} )); then
            selected_apps+=("${apps[$((10#$token - 1))]}")
        else
            echo "Warning: ignoring invalid selection '$token'." >&2
        fi
    done
}

# Appends every entry of the array named $1 to selected_apps (for --install-all).
select_all_apps() {
    local -n apps="$1"
    selected_apps+=("${apps[@]}")
}

[[ $INSTALL_ALL -eq 1 ]] && log "Apps" "--install-all: installing every app in every category, no menus"
for i in "${!category_names[@]}"; do
    if [[ $INSTALL_ALL -eq 1 ]]; then
        select_all_apps "${category_arrays[$i]}"
    elif ! show_category_menu "${category_names[$i]}" "${category_arrays[$i]}"; then
        echo "Selection cancelled. Exiting."
        exit 1
    fi
done

selected_flatpaks=()
selected_dnf=()
want_vscode=0
want_claude_code=0
selected_weblinks=()
want_osquery=0
want_zimmerman=0
want_networkminer=0
selected_msrepo=()
selected_uv=()
selected_github=()
for entry in "${selected_apps[@]}"; do
    IFS='|' read -r _ kind id <<< "$entry"
    case "$kind" in
        flatpak) selected_flatpaks+=("$id") ;;
        dnf) selected_dnf+=("$id") ;;
        vscode) want_vscode=1 ;;
        claudecode) want_claude_code=1 ;;
        weblink) selected_weblinks+=("$entry") ;;
        osquery) want_osquery=1 ;;
        msrepo) read -ra pkgs <<< "$id"; selected_msrepo+=("${pkgs[@]}") ;;
        uv) selected_uv+=("$id") ;;
        github) selected_github+=("$id") ;;
        zimmerman) want_zimmerman=1 ;;
        networkminer) want_networkminer=1 ;;
    esac
    # The scanner needs its updater to get virus definitions.
    [[ "$kind|$id" == "dnf|clamav" ]] && selected_dnf+=(clamav-freshclam)
done
#endregion

#region Flatpak setup + apps
log "Flatpak" "Switching from the limited Fedora remote to Flathub..."
flatpak remote-list | grep -q '^fedora' && flatpak remote-delete fedora
flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo

if [[ ${#selected_flatpaks[@]} -gt 0 ]]; then
    flatpak install -y --noninteractive flathub "${selected_flatpaks[@]}"
else
    log "Flatpak" "No Flatpak apps selected"
fi
#endregion

#region CLI tools / archive support (always installed) + selected dnf apps
sudo dnf install -y "${base_packages[@]}"
[[ ${#selected_dnf[@]} -gt 0 ]] && sudo dnf install -y "${selected_dnf[@]}"

# Packet capture as a normal user needs the wireshark group (takes effect after
# logging out and back in).
if [[ " ${selected_dnf[*]} " == *" wireshark "* ]] && ! id -nG "$USER" | grep -qw wireshark; then
    sudo usermod -aG wireshark "$USER"
    log "Wireshark" "Added $USER to the wireshark group"
fi
#endregion

#region Incident response tools from outside Fedora's repos (only if selected)
# A failure here is reported and the rest of setup carries on.
install_github_tool() {
    local repo="$1" cmd pattern json info name url digest tag tmp
    read -r cmd pattern <<< "$(github_tool_info "$repo")"
    json=$(curl -fsSL "https://api.github.com/repos/$repo/releases/latest") || return 1
    info=$(python3 -c '
import json, re, sys
release = json.load(sys.stdin)
for a in release["assets"]:
    if re.search(sys.argv[1], a["name"]):
        print(a["name"], a["browser_download_url"], a.get("digest") or "none", release["tag_name"])
        break' "$pattern" <<< "$json") || return 1
    read -r name url digest tag <<< "$info"
    [[ -n "$name" ]] || { echo "No matching download in the latest $repo release" >&2; return 1; }

    tmp=$(mktemp -d) || return 1
    # GitHub publishes a SHA-256 for each file; refuse anything that doesn't match it.
    if curl -fsSL -o "$tmp/$name" "$url" &&
        [[ "$digest" == "sha256:$(sha256sum "$tmp/$name" | cut -d' ' -f1)" ]] &&
        case "$name" in
            *.zip) unzip -qo "$tmp/$name" "$cmd" -d "$tmp" ;;
            *) gunzip -c "$tmp/$name" > "$tmp/$cmd" ;;
        esac &&
        mkdir -p "$BIN_DIR" && install -m 755 "$tmp/$cmd" "$BIN_DIR/$cmd"; then
        rm -rf "$tmp"
        log "$cmd" "$tag installed to $BIN_DIR"
    else
        rm -rf "$tmp"
        echo "$name: download failed or its checksum is missing or wrong" >&2
        return 1
    fi
}

# The author's own downloader only handles Windows paths, so fetch the .NET builds
# directly. Windows-only programs are left out.
install_zimmerman_tools() {
    local page url urls name tmp config dir failed=0
    page=$(curl -fsSL https://tools.ericzimmermanstools.com) || return 1
    urls=$(grep -oE 'https://download\.ericzimmermanstools\.com/net/[A-Za-z0-9_.-]+\.zip' <<< "$page" | sort -u)
    [[ -n "$urls" ]] || { echo "No downloads found on the tools page" >&2; return 1; }
    mkdir -p "$BIN_DIR"
    tmp=$(mktemp -d) || return 1
    for url in $urls; do
        name=$(basename "$url" .zip)
        [[ "$name" == VSCMount ]] && continue   # mounts Windows volume shadow copies
        if ! curl -fsSL -o "$tmp/$name.zip" "$url" || ! unzip -qo "$tmp/$name.zip" -d "$tmp/$name"; then
            echo "Couldn't download $name" >&2; failed=1; continue
        fi
        config=$(find "$tmp/$name" -name '*.runtimeconfig.json' | head -1)
        # Skip the graphical, Windows-only ones.
        [[ -z "$config" ]] || grep -q 'Microsoft.WindowsDesktop.App' "$config" && continue
        dir="$IR_TOOLS_DIR/zimmerman/$name"
        mkdir -p "$dir" && cp -R "$tmp/$name/." "$dir/" || { failed=1; continue; }
        config="${config#"$tmp/$name/"}"
        # Roll forward: the tools target .NET 10, and a newer one may be installed.
        printf '#!/bin/sh\nDOTNET_ROLL_FORWARD=Major exec dotnet "%s" "$@"\n' \
            "$dir/${config%.runtimeconfig.json}.dll" > "$BIN_DIR/$name"
        chmod +x "$BIN_DIR/$name"
        log "Zimmerman tools" "$name"
    done
    rm -rf "$tmp"
    return $failed
}

install_networkminer() {
    local tmp dir="$IR_TOOLS_DIR/NetworkMiner"
    tmp=$(mktemp -d) || return 1
    # Copied over the top, never deleted first: NetworkMiner keeps extracted evidence
    # (AssembledFiles) in its own folder.
    if curl -fsSL -o "$tmp/nm.zip" "https://www.netresec.com/?download=NetworkMiner" &&
        unzip -qo "$tmp/nm.zip" -d "$tmp/nm" &&
        mkdir -p "$dir" "$BIN_DIR" "$HOME/.local/share/applications" &&
        cp -R "$tmp"/nm/NetworkMiner_*/. "$dir/"; then
        rm -rf "$tmp"
    else
        rm -rf "$tmp"
        return 1
    fi
    printf '#!/bin/sh\nexec mono "%s" --noupdatecheck "$@"\n' "$dir/NetworkMiner.exe" > "$BIN_DIR/networkminer"
    chmod +x "$BIN_DIR/networkminer"
    cat > "$HOME/.local/share/applications/networkminer.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=NetworkMiner
Comment=Network forensics
Exec="$BIN_DIR/networkminer"
Icon=network-wired
Categories=Network;
EOF
}

if [[ $want_osquery -eq 1 ]]; then
    sudo tee /etc/yum.repos.d/osquery.repo >/dev/null <<'EOF'
[osquery]
name=osquery
baseurl=https://pkg.osquerypackages.com/rpm/$basearch/
enabled=1
gpgcheck=1
gpgkey=https://pkg.osquery.io/rpm/GPG
skip_if_unavailable=1
EOF
    sudo dnf install -y osquery
fi

if [[ ${#selected_msrepo[@]} -gt 0 ]]; then
    # includepkgs limits this repo to Sysinternals, so its .NET and other packages can't
    # replace Fedora's.
    sudo tee /etc/yum.repos.d/microsoft-sysinternals.repo >/dev/null <<'EOF'
[microsoft-sysinternals]
name=Microsoft Sysinternals
baseurl=https://packages.microsoft.com/fedora/$releasever/prod/
enabled=1
gpgcheck=1
gpgkey=https://packages.microsoft.com/keys/microsoft-2025.asc https://packages.microsoft.com/keys/microsoft.asc
includepkgs=procdump,procmon,sysmonforlinux,sysinternalsebpf
skip_if_unavailable=1
EOF
    # One at a time, so one that's missing for this Fedora release doesn't block the rest.
    for package in "${selected_msrepo[@]}"; do
        sudo dnf install -y "$package" || log "Sysinternals" "WARNING: $package failed to install"
    done
fi

if [[ ${#selected_uv[@]} -gt 0 ]]; then
    sudo dnf install -y uv
    for package in "${selected_uv[@]}"; do
        uv tool install "$package" || log "$package" "WARNING: failed to install"
    done
fi

if [[ ${#selected_github[@]} -gt 0 || $want_zimmerman -eq 1 || $want_networkminer -eq 1 ]]; then
    sudo dnf install -y unzip
fi
for repo in "${selected_github[@]}"; do
    install_github_tool "$repo" || log "$repo" "WARNING: failed to install"
done
if [[ $want_zimmerman -eq 1 ]]; then
    sudo dnf install -y dotnet-runtime-10.0
    install_zimmerman_tools || log "Zimmerman tools" "WARNING: some tools failed to install"
fi
if [[ $want_networkminer -eq 1 ]]; then
    sudo dnf install -y mono-devel mono-winforms libgdiplus gtk2
    install_networkminer || log "NetworkMiner" "WARNING: failed to install"
fi
#endregion

#region AI apps (only if selected)
if [[ $want_claude_code -eq 1 ]]; then
    if command -v claude >/dev/null 2>&1 || [[ -x "$HOME/.local/bin/claude" ]]; then
        log "Claude Code" "Already installed"
    else
        # Anthropic's official installer - runs as you (not sudo) and installs
        # under ~/.local, same as the claude-code cask / winget package elsewhere.
        curl -fsSL https://claude.ai/install.sh | bash
    fi
fi

for entry in "${selected_weblinks[@]}"; do
    IFS='|' read -r name _ url <<< "$entry"
    app_name="${name%% (*}"   # "Claude (web app launcher)" -> "Claude"
    slug=$(echo "$app_name" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-' | sed -E 's/^-+//; s/-+$//')
    desktop_file="$HOME/.local/share/applications/$slug-web.desktop"
    mkdir -p "$(dirname "$desktop_file")"
    cat > "$desktop_file" <<EOF
[Desktop Entry]
Type=Application
Name=$app_name
Comment=Opens $url in your web browser
Exec=xdg-open $url
Icon=web-browser
Categories=Network;
EOF
    log "$app_name" "Launcher added to the app grid (opens $url)"
done
#endregion

#region VS Code (Microsoft repo, only if selected)
if [[ $want_vscode -eq 1 ]] && ! rpm -q code >/dev/null 2>&1; then
    sudo rpm --import https://packages.microsoft.com/keys/microsoft.asc
    sudo tee /etc/yum.repos.d/vscode.repo >/dev/null <<'EOF'
[code]
name=Visual Studio Code
baseurl=https://packages.microsoft.com/yumrepos/vscode
enabled=1
gpgcheck=1
gpgkey=https://packages.microsoft.com/keys/microsoft.asc
EOF
    sudo dnf install -y code
fi
#endregion

#region Fonts
sudo dnf install -y "${font_packages[@]}"

# --nodigest --nosignature is required here because this particular rpm is
# unsigned (it's a self-extracting installer, not a normal RPM Fusion/Fedora
# package) - that's expected for this specific package, not a shortcut.
if ! rpm -q msttcore-fonts-installer >/dev/null 2>&1; then
    sudo rpm -i --nodigest --nosignature \
        https://downloads.sourceforge.net/project/mscorefonts2/rpms/msttcore-fonts-installer-2.6-1.noarch.rpm
    sudo fc-cache -f
fi
#endregion

#region AppImage support (FUSE - used by Gear Lever and AppImages in general)
sudo dnf install -y "${fuse_packages[@]}"
#endregion

#region AMD drivers + hardware video acceleration
sudo dnf install -y "${amd_packages[@]}"
sudo dnf install -y "${amd_freeworld_packages[@]}"
#endregion

#region Codecs
# Replace the neutered ffmpeg with the full RPM Fusion build.
sudo dnf swap -y ffmpeg-free ffmpeg --allowerasing
sudo dnf install -y "${ffmpeg_packages[@]}"

# Quoting the globs (instead of the old backslash-escaped brace expansion)
# so dnf gets the literal wildcard pattern without relying on bash not
# matching a local file by coincidence.
sudo dnf install -y "${gstreamer_packages[@]}" --exclude=gstreamer1-plugins-bad-free-devel

# On dnf5, "group install" can report "no package changes" if the group's
# packages are already present from the steps above - that's fine, it just
# means there's nothing left to do.
for group in "${dnf_groups[@]}"; do
    sudo dnf group install -y "$group"
done
#endregion

#region GNOME Tweaks + extensions
# Preferences (button layout, clock, terminal, AirPlay, GNOME Software autostart)
# live in 02.Configure-Fedora.sh - this region only installs things.
if [[ $HAVE_DESKTOP_SESSION -eq 1 ]]; then
    # gnome-extensions-cli install (pip) fails on modern Fedora with
    # "externally-managed-environment" - pipx (with access to the
    # system PyGObject/dbus bindings it needs) is what the project itself
    # recommends instead.
    sudo dnf install -y "${gnome_packages[@]}"
    export PATH="$HOME/.local/bin:$PATH"
    if ! pipx list 2>/dev/null | grep -q gnome-extensions-cli; then
        pipx install --system-site-packages gnome-extensions-cli
    fi

    if command -v gnome-extensions-cli >/dev/null 2>&1; then
        # 307 is Dash to Dock's own extensions.gnome.org ID - installing it
        # by number as well as by UUID would just reinstall the same
        # extension a second time, so only one form is kept.
        for extension in "${gnome_extensions[@]}"; do
            gnome-extensions-cli install "$extension" || true
        done
        log "GNOME Extensions" "Gnome extensions installed - log out/in (or restart GNOME Shell) to activate it"
    fi
else
    log "GNOME extensions" "No desktop session detected in this shell - skipped GNOME Tweaks/extension installs. Run this script from a terminal inside your GNOME session to pick those up."
fi
#endregion

echo
log "Done" "Setup complete."
echo "Next: run ./02.Configure-Fedora.sh --run (from your GNOME session) to apply preference settings,"
echo "then log out and back in (or reboot) so GNOME extensions and group changes take full effect."

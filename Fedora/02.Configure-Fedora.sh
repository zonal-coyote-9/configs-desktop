#!/usr/bin/env bash

# Script Name: 02.Configure-Fedora.sh
# Description: First-run preference tweaks for Fedora Workstation (GNOME) - the
#              counterpart to 02.Configure-Mac.py and 02.Configure-Windows.ps1.
# Author: Tsull
# Usage: ./02.Configure-Fedora.sh --run | --report   (no options shows help; run after 01.Setup-Fedora.sh, as your normal
#        user, from a terminal inside your GNOME session - it sudos internally
#        for the one system-wide step)
# Notes: Safe to re-run - every step just re-applies the same setting.

set -uo pipefail

log() { echo "[$1] $2"; }

# Prompt and palette files installed below live next to this script, in Terminal/.
TERMINAL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/Terminal"

print_usage() {
    echo "Usage: ./02.Configure-Fedora.sh --run | --report"
    echo "  Applies GNOME preferences (window buttons, 24-hour clock, Ptyxis opacity and"
    echo "  One Half Dark palette), installs the shared shell prompt to ~/.bashrc.d,"
    echo "  stops GNOME Software autostarting, enables AirPlay speaker discovery, and"
    echo "  makes DuckDuckGo Firefox's default search engine."
    echo "  Run as your normal user from a terminal inside your GNOME session."
    echo "  --run                Apply the settings."
    echo "  --report             Compare every setting with what this script would set,"
    echo "                       without changing anything."
    echo "  -h, --help           Show this help. Running with no options also shows it."
}

# No cloud-folder redirection here (unlike the Mac and Windows scripts): Proton Drive has no
# Linux sync app yet. Add it back, the same way as 02.Configure-Mac.py, once it does.

RUN=0
REPORT=0
# Accept PowerShell-style switches too, so the same ones work on every platform:
# -InstallAll, -installall and --Install-All all mean --install-all.
SWITCHES=(--run --report --help)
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
        --run) RUN=1 ;;
        --report) REPORT=1 ;;
        -h|--help) print_usage; exit 0 ;;
        *) echo "Unknown option: $1 (run with --help)" >&2; exit 1 ;;
    esac
    shift
done
if [[ $RUN -eq 1 && $REPORT -eq 1 ]]; then
    echo "--run and --report can't be combined - pick one." >&2
    exit 1
fi
if [[ $RUN -eq 0 && $REPORT -eq 0 ]]; then
    print_usage
    exit 0
fi

#region Setup / safety
if [[ $EUID -eq 0 ]]; then
    echo "Run this as your normal user, not as root/sudo directly." >&2
    echo "These are per-user GNOME/PipeWire settings - running as root would" >&2
    echo "apply them to root's profile instead of yours." >&2
    exit 1
fi

# gsettings and the PipeWire user services need the desktop session's D-Bus.
if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" && -z "${XDG_CURRENT_DESKTOP:-}" ]]; then
    echo "No desktop session detected in this shell. Run this from a terminal" >&2
    echo "inside your GNOME session." >&2
    exit 1
fi

#endregion

#region Firefox helpers
# Firefox reads enterprise policies from policies.json: /etc/firefox/policies, plus the
# distribution folder of Fedora's firefox package. (Same helpers as 05.Secure-Fedora.sh,
# copied so this script runs on its own; both merge keys, so neither overwrites the other.)
# The Flatpak Firefox reads neither.
firefox_policy_paths() {
    local paths=("/etc/firefox/policies/policies.json")
    local bin_dir
    bin_dir=$(rpm -ql firefox 2>/dev/null | grep -E '/firefox$' | head -1 | xargs dirname 2>/dev/null || true)
    [[ -n "$bin_dir" ]] && paths+=("$bin_dir/distribution/policies.json")
    printf '%s\n' "${paths[@]}"
}

ff_merge_policies() {
    # $1 = JSON object (as a string) of keys to merge under "policies". Needs sudo.
    local new_json="$1" target
    while IFS= read -r target; do
        sudo mkdir -p "$(dirname "$target")"
        sudo python3 - "$target" "$new_json" <<'PYEOF'
import json, sys
target, new_policies = sys.argv[1], json.loads(sys.argv[2])
try:
    with open(target) as f:
        data = json.load(f)
except (FileNotFoundError, json.JSONDecodeError):
    data = {}
data.setdefault("policies", {}).update(new_policies)
with open(target, "w") as f:
    json.dump(data, f, indent=2)
PYEOF
    done < <(firefox_policy_paths)
}

ff_get_value() {
    # $1 = dotted key path under "policies", e.g. "SearchEngines.Default"; prints it or "not set"
    local key="$1" target val
    while IFS= read -r target; do
        [[ -f "$target" ]] || continue
        val=$(python3 - "$target" "$key" <<'PYEOF'
import json, sys
target, key = sys.argv[1], sys.argv[2]
try:
    with open(target) as f:
        node = json.load(f).get("policies", {})
except (OSError, json.JSONDecodeError):
    sys.exit(0)
for part in key.split("."):
    if not isinstance(node, dict) or part not in node:
        sys.exit(0)
    node = node[part]
print(node if not isinstance(node, (dict, list)) else json.dumps(node))
PYEOF
)
        if [[ -n "$val" ]]; then echo "$val"; return; fi
    done < <(firefox_policy_paths)
    echo "not set"
}
#endregion

#region Report (read-only - compares each setting with what this script would set)
if [[ $REPORT -eq 1 ]]; then
    REPORT_ROWS=()
    # report_row CATEGORY SETTING EXPECTED FOUND [OK] - OK (1/0) overrides EXPECTED == FOUND.
    report_row() {
        local ok="${5:-}"
        [[ -z "$ok" ]] && { [[ "$3" == "$4" ]] && ok=1 || ok=0; }
        REPORT_ROWS+=("$1"$'\t'"$2"$'\t'"$3"$'\t'"$4"$'\t'"$([[ $ok -eq 1 ]] && echo OK || echo MISMATCH)")
    }
    gget() { gsettings get "$@" 2>/dev/null | sed -E "s/^'(.*)'$/\1/"; }
    file_state() {  # file_state SOURCE DEST
        if [[ ! -f "$2" ]]; then echo missing
        elif cmp -s "$1" "$2"; then echo "same as repo"
        else echo different; fi
    }
    schemas=$(gsettings list-schemas 2>/dev/null)

    report_row "Windows" "Title bar buttons" ":minimize,maximize,close" "$(gget org.gnome.desktop.wm.preferences button-layout)"
    report_row "Clock" "Top bar clock format" "24h" "$(gget org.gnome.desktop.interface clock-format)"
    for schema in org.gtk.Settings.FileChooser org.gtk.gtk4.Settings.FileChooser; do
        grep -qx "$schema" <<< "$schemas" && report_row "Clock" "$schema clock format" "24h" "$(gget "$schema" clock-format)"
    done

    if grep -qx org.gnome.Ptyxis <<< "$schemas"; then
        ptyxis_profile=$(gget org.gnome.Ptyxis default-profile-uuid)
        if [[ -n "$ptyxis_profile" ]]; then
            ptyxis_profile_path="org.gnome.Ptyxis.Profile:/org/gnome/Ptyxis/Profiles/$ptyxis_profile/"
            opacity=$(gget "$ptyxis_profile_path" opacity)
            report_row "Ptyxis" "Default profile opacity" "0.90" "${opacity:-(not set)}" \
                "$(awk -v o="$opacity" 'BEGIN { print (o != "" && o - 0.90 < 0.001 && 0.90 - o < 0.001) ? 1 : 0 }')"
            report_row "Ptyxis" "Default profile palette" "One Half Dark" "$(gget "$ptyxis_profile_path" palette)"
        else
            report_row "Ptyxis" "Default profile" "found" "couldn't read default-profile-uuid"
        fi
        report_row "Ptyxis" "One Half Dark palette file" "same as repo" \
            "$(file_state "$TERMINAL_DIR/One Half Dark.palette" "$HOME/.local/share/org.gnome.Ptyxis/palettes/One Half Dark.palette")"
    fi

    report_row "Firefox" "SearchEngines.Default" "DuckDuckGo" "$(ff_get_value SearchEngines.Default)"
    # Developer tools are on unless a policy turns them off.
    report_row "Firefox" "Developer tools" "available" \
        "$([[ "$(ff_get_value DisableDeveloperTools)" == "True" ]] && echo "disabled by policy" || echo available)"

    report_row "Shell" "~/.bashrc.d/prompt.sh" "same as repo" "$(file_state "$TERMINAL_DIR/prompt.sh" "$HOME/.bashrc.d/prompt.sh")"
    grep -q 'bashrc\.d' "$HOME/.bashrc" 2>/dev/null
    report_row "Shell" "~/.bashrc loads ~/.bashrc.d" "yes" "$([[ $? -eq 0 ]] && echo yes || echo no)"

    report_row "GNOME Software" "Background autostart at login" "disabled" \
        "$([[ -f /etc/xdg/autostart/org.gnome.Software.desktop ]] && echo enabled || echo disabled)"

    if [[ -f /usr/share/pipewire/pipewire.conf.d/50-raop.conf ]]; then airplay="enabled (pipewire-config-raop)"
    elif [[ -f "$HOME/.config/pipewire/pipewire.conf.d/50-raop-discover.conf" ]]; then airplay="enabled (per-user drop-in)"
    else airplay="disabled"; fi
    report_row "AirPlay" "Speaker discovery" "enabled" "$airplay" "$([[ "$airplay" == enabled* ]] && echo 1 || echo 0)"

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
    if [[ $mismatches -gt 0 ]]; then echo "$mismatches setting(s) would change."; else echo "Every setting already matches."; fi
    exit 0
fi
#endregion

#region GNOME preferences
gsettings set org.gnome.desktop.wm.preferences button-layout ":minimize,maximize,close"
log "Windows" "Minimize/maximize/close buttons shown"

# 24-hour time for the top bar clock, and for GTK file choosers (they have
# their own setting, separate from the shell's).
gsettings set org.gnome.desktop.interface clock-format '24h'
gsettings set org.gtk.Settings.FileChooser clock-format '24h' 2>/dev/null || true
gsettings set org.gtk.gtk4.Settings.FileChooser clock-format '24h' 2>/dev/null || true
log "Clock" "24-hour time enabled"

if gsettings list-schemas | grep -q '^org.gnome.Ptyxis$'; then
    ptyxis_profile=$(gsettings get org.gnome.Ptyxis default-profile-uuid 2>/dev/null | tr -d "'")
    if [[ -n "$ptyxis_profile" ]]; then
        ptyxis_profile_path="org.gnome.Ptyxis.Profile:/org/gnome/Ptyxis/Profiles/$ptyxis_profile/"
        gsettings set "$ptyxis_profile_path" opacity 0.90
        log "Ptyxis" "Opacity set to 0.90 on default profile ($ptyxis_profile)"

        # One Half Dark, the colour scheme shared with the Mac and Windows setups. Ptyxis
        # doesn't ship it, so it's installed as a user palette; the palette's ID is its
        # file name without .palette.
        palette_file="$TERMINAL_DIR/One Half Dark.palette"
        if [[ -f "$palette_file" ]]; then
            mkdir -p "$HOME/.local/share/org.gnome.Ptyxis/palettes"
            cp "$palette_file" "$HOME/.local/share/org.gnome.Ptyxis/palettes/"
            gsettings set "$ptyxis_profile_path" palette 'One Half Dark'
            log "Ptyxis" "One Half Dark palette set on default profile - close and reopen Ptyxis to see it"
        else
            log "Ptyxis" "Palette file not found at $palette_file - clone the whole repository to install it"
        fi
    else
        log "Ptyxis" "Could not determine default profile UUID - skipped opacity and palette"
    fi
fi
#endregion

#region Firefox
# Default search engine DuckDuckGo (built in to Firefox). The SearchEngines policy works on
# regular Firefox releases from 139 on (ESR-only before). "Default" isn't locked: Firefox
# switches to it when the policy is first applied, and you can still pick another engine.
ff_merge_policies '{"SearchEngines": {"Default": "DuckDuckGo"}}'
log "Firefox" "Default search engine set to DuckDuckGo - restart Firefox to see it"
# Developer tools are on by default; only a DisableDeveloperTools policy turns them off.
if [[ "$(ff_get_value DisableDeveloperTools)" == "True" ]]; then
    ff_merge_policies '{"DisableDeveloperTools": false}'
    log "Firefox" "Developer tools re-enabled (a policy had turned them off)"
else
    log "Firefox" "Developer tools already available"
fi
#endregion

#region Shell prompt
# Same prompt and ls colours as Mac/Terminal/.zshrc and the PowerShell profiles.
# Fedora's default ~/.bashrc loads every file in ~/.bashrc.d, so the prompt goes there
# rather than replacing ~/.bashrc; an older .bashrc without that loop gets it added.
if [[ -f "$TERMINAL_DIR/prompt.sh" ]]; then
    mkdir -p "$HOME/.bashrc.d"
    cp "$TERMINAL_DIR/prompt.sh" "$HOME/.bashrc.d/prompt.sh"
    if ! grep -q 'bashrc\.d' "$HOME/.bashrc" 2>/dev/null; then
        cat >> "$HOME/.bashrc" <<'EOF'

# Added by 02.Configure-Fedora.sh - load ~/.bashrc.d/*, as Fedora's default .bashrc does.
if [ -d ~/.bashrc.d ]; then
    for rc in ~/.bashrc.d/*; do
        [ -f "$rc" ] && . "$rc"
    done
    unset rc
fi
EOF
        log "Shell" "Added a ~/.bashrc.d loader to ~/.bashrc"
    fi
    log "Shell" "Prompt and ls colours installed to ~/.bashrc.d/prompt.sh - open a new terminal to see them"
else
    log "Shell" "prompt.sh not found at $TERMINAL_DIR - clone the whole repository to install it"
fi
#endregion

#region GNOME Software autostart
# Stops GNOME Software from starting in the background at every login to check
# for updates (04.Update-Fedora.sh handles updates instead). System-wide file,
# hence sudo.
if [[ -f /etc/xdg/autostart/org.gnome.Software.desktop ]]; then
    sudo rm -f /etc/xdg/autostart/org.gnome.Software.desktop
    log "GNOME Software" "Background autostart at login disabled"
else
    log "GNOME Software" "Autostart already disabled"
fi
#endregion

#region AirPlay speaker discovery (PipeWire RAOP)
# Makes AirPlay speakers on the network show up as audio outputs. Configured
# permanently, rather than with a one-off 'pactl load-module' that's lost at the
# next reboot or audio restart.
#
# Fedora 43+ ships this as the pipewire-config-raop package (a system-wide
# drop-in). On older releases that package doesn't exist, so the same setting
# goes in a per-user drop-in instead. Only one of the two is used - loading the
# module twice would list every speaker twice.
raop_system_conf="/usr/share/pipewire/pipewire.conf.d/50-raop.conf"
raop_user_conf="$HOME/.config/pipewire/pipewire.conf.d/50-raop-discover.conf"

if [[ ! -f "$raop_system_conf" ]]; then
    sudo dnf install -y pipewire-config-raop >/dev/null 2>&1
fi

if [[ -f "$raop_system_conf" ]]; then
    # The package covers it - drop the per-user copy from an earlier run, if any.
    rm -f "$raop_user_conf"
    log "AirPlay" "Discovery enabled via the pipewire-config-raop package"
else
    mkdir -p "$(dirname "$raop_user_conf")"
    cat > "$raop_user_conf" <<'EOF'
# Managed by 02.Configure-Fedora.sh - discovers AirPlay (RAOP) speakers on the network.
context.modules = [
    {   name = libpipewire-module-raop-discover
        args = { }
    }
]
EOF
    log "AirPlay" "Discovery enabled via $raop_user_conf"
fi

# Restart the audio services so it takes effect now (audio drops for a second).
systemctl --user restart pipewire pipewire-pulse wireplumber 2>/dev/null \
    && log "AirPlay" "Audio services restarted - AirPlay speakers should now appear in Sound settings" \
    || log "AirPlay" "Couldn't restart audio services - takes effect at next login"
#endregion

echo
log "Done" "Configuration complete."
echo "Log out and back in (or reboot) so the button layout and clock changes apply everywhere."

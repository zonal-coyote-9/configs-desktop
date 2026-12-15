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
    echo "  stops GNOME Software autostarting, and enables AirPlay speaker discovery."
    echo "  Optionally moves Desktop/Documents/Downloads into OneDrive so they sync."
    echo "  Run as your normal user from a terminal inside your GNOME session."
    echo "  --run                Apply the settings, asking about cloud storage unless"
    echo "                       --cloudstorage is given."
    echo "  --cloudstorage NAME  'OneDrive', or 'None' to skip. Moves Desktop/Documents/"
    echo "                       Downloads into OneDrive's sync folder (same layout as the"
    echo "                       Mac and Windows scripts). Implies --run."
    echo "  --report             Compare every setting with what this script would set,"
    echo "                       without changing anything. Folder redirection is only"
    echo "                       checked when --cloudstorage is given too."
    echo "  -h, --help           Show this help. Running with no options also shows it."
}

# Same option as 02.Configure-Mac.py --cloudstorage. OneDrive is the only provider here:
# OneDrive, Proton Drive and iCloud Drive have no official Linux apps, and Fedora's own
# repos carry a community OneDrive client (the 'onedrive' package, offered by
# 01.Setup-Fedora.sh). Accepts any case and spacing, like the Mac script.
CLOUD_PROVIDERS=("OneDrive")
parse_cloud_provider() {
    local key
    key=$(echo "$1" | tr '[:upper:]' '[:lower:]' | tr -d ' -')
    case "$key" in
        none|skip|no) CLOUD_PROVIDER="" ;;
        onedrive|one) CLOUD_PROVIDER="OneDrive" ;;
        *) echo "Unknown cloud storage '$1' - use 'OneDrive' or 'None'." >&2; exit 1 ;;
    esac
}

# Moves Desktop/Documents/Downloads into the cloud sync folder and leaves symlinks behind,
# exactly like 02.Configure-Mac.py, with the same layout in the cloud (Downloads goes
# inside Documents, since it isn't one of OneDrive's standard folders).
REDIRECTIONS=(
    "Desktop|Desktop"
    "Documents|Documents"
    "Downloads|Documents/Downloads"
)

# The OneDrive client's sync folder, or nothing if it isn't set up yet. It counts as set
# up once you've signed in (the client has saved a refresh token) and the folder exists.
find_cloud_root() {
    local config_dir="$HOME/.config/onedrive" sync_dir
    [[ -f "$config_dir/refresh_token" ]] || return 0
    sync_dir=$(sed -n 's/^[[:space:]]*sync_dir[[:space:]]*=[[:space:]]*"\{0,1\}\([^"]*\)"\{0,1\}[[:space:]]*$/\1/p' \
        "$config_dir/config" 2>/dev/null | tail -n 1)
    sync_dir=${sync_dir:-~/OneDrive}
    sync_dir=${sync_dir/#\~/$HOME}
    [[ -d "$sync_dir" ]] && echo "$sync_dir"
}

RUN=0
REPORT=0
CLOUD_PROVIDER_GIVEN=0
CLOUD_PROVIDER=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --run|--Run) RUN=1 ;;
        --report|--Report) REPORT=1 ;;
        --cloudstorage|--cloud-storage)
            [[ $# -ge 2 ]] || { echo "$1 needs a value: 'OneDrive' or 'None'." >&2; exit 1; }
            parse_cloud_provider "$2"; CLOUD_PROVIDER_GIVEN=1; RUN=1; shift ;;
        --cloudstorage=*|--cloud-storage=*)
            parse_cloud_provider "${1#*=}"; CLOUD_PROVIDER_GIVEN=1; RUN=1 ;;
        -h|--help) print_usage; exit 0 ;;
        *) echo "Unknown option: $1 (run with --help)" >&2; exit 1 ;;
    esac
    shift
done
# --cloudstorage on its own implies --run; with --report it only says what to compare.
[[ $REPORT -eq 1 ]] && RUN=0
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

# Asked up front, before the sudo prompt and the slower steps, so the rest runs unattended.
if [[ $CLOUD_PROVIDER_GIVEN -eq 0 && $REPORT -eq 0 ]]; then
    while true; do
        echo
        echo "Redirect Desktop/Documents/Downloads into cloud storage?"
        echo "  0) None - leave the folders where they are"
        for i in "${!CLOUD_PROVIDERS[@]}"; do
            echo "  $((i + 1))) ${CLOUD_PROVIDERS[$i]}"
        done
        read -rp "Choice [0]: " choice
        choice=${choice:-0}
        if [[ "$choice" == "0" ]]; then
            CLOUD_PROVIDER=""
            break
        elif [[ "$choice" =~ ^[0-9]+$ ]] && (( 10#$choice >= 1 && 10#$choice <= ${#CLOUD_PROVIDERS[@]} )); then
            CLOUD_PROVIDER="${CLOUD_PROVIDERS[$((10#$choice - 1))]}"
            break
        fi
        echo "Invalid selection: '$choice'." >&2
    done
fi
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

    report_row "Shell" "~/.bashrc.d/prompt.sh" "same as repo" "$(file_state "$TERMINAL_DIR/prompt.sh" "$HOME/.bashrc.d/prompt.sh")"
    grep -q 'bashrc\.d' "$HOME/.bashrc" 2>/dev/null
    report_row "Shell" "~/.bashrc loads ~/.bashrc.d" "yes" "$([[ $? -eq 0 ]] && echo yes || echo no)"

    report_row "GNOME Software" "Background autostart at login" "disabled" \
        "$([[ -f /etc/xdg/autostart/org.gnome.Software.desktop ]] && echo enabled || echo disabled)"

    if [[ -f /usr/share/pipewire/pipewire.conf.d/50-raop.conf ]]; then airplay="enabled (pipewire-config-raop)"
    elif [[ -f "$HOME/.config/pipewire/pipewire.conf.d/50-raop-discover.conf" ]]; then airplay="enabled (per-user drop-in)"
    else airplay="disabled"; fi
    report_row "AirPlay" "Speaker discovery" "enabled" "$airplay" "$([[ "$airplay" == enabled* ]] && echo 1 || echo 0)"

    if [[ -n "$CLOUD_PROVIDER" ]]; then
        cloud_root=$(find_cloud_root)
        if [[ -z "$cloud_root" ]]; then
            report_row "Cloud storage" "OneDrive sync folder" "found" "not set up yet"
        else
            for entry in "${REDIRECTIONS[@]}"; do
                name="${entry%%|*}"; target="$cloud_root/${entry#*|}"; local_dir="$HOME/$name"
                if [[ -L "$local_dir" ]]; then found="link to $(readlink "$local_dir")"
                elif [[ -d "$local_dir" ]]; then found="local folder"
                else found="missing"; fi
                report_row "Cloud storage" "~/$name" "link to ${target/#$HOME/~}" "${found/$HOME/~}" \
                    "$([[ -L "$local_dir" && "$(readlink -f "$local_dir")" == "$(readlink -f "$target")" ]] && echo 1 || echo 0)"
            done
        fi
    else
        echo "Folder redirection not checked - add --cloudstorage OneDrive to compare it too."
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

#region Cloud storage folder redirection
# REDIRECTIONS and find_cloud_root are defined near the top, next to --cloudstorage.
redirect_folder() {
    local local_dir="$HOME/$1" cloud_dir="$2/$3" item dest
    local -a items remaining

    if [[ -L "$local_dir" ]]; then
        log "Cloud storage" "$local_dir is already a symlink, skipping"
        return
    fi
    mkdir -p "$cloud_dir"

    if [[ -d "$local_dir" ]]; then
        shopt -s dotglob nullglob
        items=("$local_dir"/*)
        log "Cloud storage" "Moving ${#items[@]} item(s) from $local_dir to $cloud_dir"
        for item in "${items[@]}"; do
            dest="$cloud_dir/$(basename "$item")"
            if [[ -e "$dest" || -L "$dest" ]]; then
                echo "Skipping $(basename "$item"): already exists at $dest" >&2
                continue
            fi
            mv "$item" "$dest"
        done
        remaining=("$local_dir"/*)
        shopt -u dotglob nullglob
        if [[ ${#remaining[@]} -gt 0 ]]; then
            echo "Refusing to remove $local_dir: ${#remaining[@]} item(s) could not be moved (name conflicts with the cloud folder)" >&2
            return
        fi
        rmdir "$local_dir"
    elif [[ -e "$local_dir" ]]; then
        echo "$local_dir exists but isn't a directory, skipping" >&2
        return
    fi

    ln -s "$cloud_dir" "$local_dir"
    log "Cloud storage" "Linked $local_dir -> $cloud_dir"
}

if [[ -z "$CLOUD_PROVIDER" ]]; then
    log "Cloud storage" "Folder redirection skipped"
else
    cloud_root=$(find_cloud_root)
    if [[ -z "$cloud_root" ]]; then
        # Moving files into a folder the client isn't syncing would strand them locally
        # under a misleading name, so wait until it's really set up.
        log "Cloud storage" "OneDrive isn't set up yet - install the 'onedrive' package, run 'onedrive' once to sign in, start syncing with 'systemctl --user enable --now onedrive', then re-run with --cloudstorage OneDrive"
    else
        log "Cloud storage" "Redirecting into OneDrive at $cloud_root"
        for entry in "${REDIRECTIONS[@]}"; do
            redirect_folder "${entry%%|*}" "$cloud_root" "${entry#*|}"
        done
    fi
fi
#endregion

echo
log "Done" "Configuration complete."
echo "Log out and back in (or reboot) so the button layout and clock changes apply everywhere."

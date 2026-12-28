#!/usr/bin/env bash
#
# 06.Separate-Admin-Fedora.sh
#
# Moves day-to-day work to a standard (non-admin) account: creates a
# separate local admin account in the wheel group, checks it really works,
# and only then removes your everyday account from wheel. Afterwards sudo
# and GNOME's admin prompts need the admin account's name and password.
# This is the Fedora counterpart to 06.Separate-Admin-Mac.py and
# 06.Separate-Admin-Windows.ps1.
#
# Run it with sudo from your everyday account (--report works without
# sudo). Run with no options to show this help - nothing changes until you
# pass --run (or --new-admin).
#
# ---------------------------------------------------------------------------
# MODES
#
#   --run
#       Creates (or reuses) the admin account, then removes the everyday
#       account from wheel. Safety checks, in order - any failure stops
#       BEFORE your account is demoted:
#         1. you type YES to confirm the plan;
#         2. passwd sets the new account's password (typed twice, and
#            checked against 05.Secure-Fedora.sh --credential-hardening's
#            password rules if applied); if that fails the half-created
#            account is removed again;
#         3. it must be in wheel, have a password set, and sudo must
#            actually grant it (ALL) ALL.
#       If the admin account already exists it's reused (check 3 still
#       applies). After demoting, it warns if a sudoers rule still gives
#       the everyday account full sudo rights. Terminals you already have
#       open keep sudo until you log out - log out and back in to finish.
#
#   --report
#       Changes nothing and doesn't need sudo, so it also works from the
#       demoted account. Shows whether the everyday account is in wheel and
#       whether a separate admin account exists.
#
#   --restore-defaults
#       Adds --demote-user back to wheel. Run it from the admin account
#       (log in as it, or 'su localadmin' in a terminal), e.g.
#         sudo ./06.Separate-Admin-Fedora.sh --restore-defaults --demote-user alice
#       The admin account is left in place - deleting accounts isn't
#       offered; remove it with 'userdel -r NAME'.
#
# OPTIONS
#
#   --new-admin NAME
#       Name of the admin account to create or reuse (implies --run when no
#       mode is given). Without it you're asked.
#
#   --demote-user NAME
#       The everyday account to remove from (or, with --restore-defaults,
#       add back to) wheel. Default: the user who ran sudo.
#
# EXAMPLES
#   ./06.Separate-Admin-Fedora.sh --report
#   sudo ./06.Separate-Admin-Fedora.sh --new-admin localadmin
#   sudo ./06.Separate-Admin-Fedora.sh --restore-defaults --demote-user alice
#
# ---------------------------------------------------------------------------

set -u

#region Setup

RUN=0
REPORT=0
RESTORE_DEFAULTS=0
NEW_ADMIN=""
DEMOTE_USER=""

print_usage() {
    # The header comment block at the top of this file, minus the shebang.
    awk 'NR == 1 { next } !/^#/ { exit } { sub(/^# ?/, ""); print }' "$0"
}

if [[ $# -eq 0 ]]; then
    print_usage
    exit 0
fi

# Accept PowerShell-style switches too, so the same ones work on every platform:
# -InstallAll, -installall and --Install-All all mean --install-all.
SWITCHES=(--run --report --restore-defaults --new-admin --demote-user --help)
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
        --restore-defaults) RESTORE_DEFAULTS=1 ;;
        --new-admin) NEW_ADMIN="${2:-}"; shift ;;
        --demote-user) DEMOTE_USER="${2:-}"; shift ;;
        -h|--help) print_usage; exit 0 ;;
        *) echo "Unknown option: $1 (run with --help)" >&2; exit 1 ;;
    esac
    shift
done

if [[ $((RUN + REPORT + RESTORE_DEFAULTS)) -gt 1 ]]; then
    echo "--run, --report and --restore-defaults can't be combined - pick one." >&2
    exit 1
fi
[[ -n "$NEW_ADMIN" && $REPORT -eq 0 && $RESTORE_DEFAULTS -eq 0 ]] && RUN=1
if [[ $((RUN + REPORT + RESTORE_DEFAULTS)) -eq 0 ]]; then
    echo "Nothing to do - pass --run, --report or --restore-defaults. Run with --help for details."
    exit 0
fi

if [[ $RESTORE_DEFAULTS -eq 1 && -z "$DEMOTE_USER" ]]; then
    echo "--restore-defaults needs --demote-user NAME (the everyday account to make an admin again)." >&2
    exit 1
fi

# --report reads group membership only, so it doesn't need root.
if [[ $REPORT -eq 0 && $EUID -ne 0 ]]; then
    echo "This must be run as root. Re-run with sudo." >&2
    exit 1
fi

demote_user="${DEMOTE_USER:-${SUDO_USER:-$(id -un)}}"
if [[ "$demote_user" == "root" ]]; then
    echo "Couldn't tell which account to demote - run this with sudo from that account, or pass --demote-user NAME." >&2
    exit 1
fi

in_wheel() { id -nG "$1" 2>/dev/null | tr ' ' '\n' | grep -qx wheel; }
user_exists() { id "$1" >/dev/null 2>&1; }
sudo_grants_all() { sudo -l -U "$1" 2>/dev/null | grep -qE '\(ALL( : ALL)?\) ALL'; }

if ! user_exists "$demote_user"; then
    echo "No account named '$demote_user' on this machine - check --demote-user." >&2
    exit 1
fi

declare -a RESULTS=()
declare -a REPORT_ROWS=()

log() {
    local action="$1" status="$2"
    RESULTS+=("SeparateAdmin"$'\t'"${action}"$'\t'"${status}")
    echo "[SeparateAdmin] $action -> $status"
}

report_row() {
    local setting="$1" expected="$2" found="$3" status="OK"
    [[ "$expected" != "$found" ]] && status="MISMATCH"
    REPORT_ROWS+=("SeparateAdmin"$'\t'"${setting}"$'\t'"${expected}"$'\t'"${found}"$'\t'"${status}")
}

#endregion

#region Report
if [[ $REPORT -eq 1 ]]; then
    report_row "'$demote_user' is an administrator (wheel)" "no" "$(in_wheel "$demote_user" && echo yes || echo no)"
    if [[ -n "$NEW_ADMIN" ]]; then
        report_row "Separate admin account '$NEW_ADMIN'" "yes" "$(user_exists "$NEW_ADMIN" && in_wheel "$NEW_ADMIN" && echo yes || echo no)"
    else
        others=$(getent group wheel | cut -d: -f4 | tr ',' '\n' | grep -vx "$demote_user" | grep -v '^$' | paste -sd, -)
        report_row "Separate admin account exists (${others:-none})" "yes" "$([[ -n "$others" ]] && echo yes || echo no)"
    fi
fi
#endregion

#region Restore
if [[ $RESTORE_DEFAULTS -eq 1 ]]; then
    if in_wheel "$demote_user"; then
        log "'$demote_user' admin rights" "Already in wheel - nothing to do"
    else
        usermod -aG wheel "$demote_user"
        log "'$demote_user' admin rights" "$(in_wheel "$demote_user" && echo "Restored (log out and back in to pick it up)" || echo "FAILED - check 'id $demote_user'")"
    fi
    log "Admin account" "Left in place - deleting accounts isn't offered; remove it with 'userdel -r NAME' if you no longer need it"
fi
#endregion

#region Separate (see the header for the safety checks and their order)
if [[ $RUN -eq 1 ]]; then
    new_admin="$NEW_ADMIN"
    [[ -z "$new_admin" ]] && read -rp "Name for the new admin account (e.g. localadmin): " new_admin

    if [[ ! "$new_admin" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then
        log "Separate" "Skipped - '$new_admin' isn't a valid user name (lowercase letters, digits, _ or -, starting with a letter)"
    elif [[ "$new_admin" == "$demote_user" || "$new_admin" == "root" ]]; then
        log "Separate" "Skipped - the new admin account can't be '$new_admin'"
    else
        echo
        echo "This will $(user_exists "$new_admin" && echo reuse || echo create) the admin account '$new_admin', then remove '$demote_user' from wheel."
        echo "Afterwards '$demote_user' can't use sudo or approve admin prompts - you'll use '$new_admin' and its password instead."
        read -rp "Type YES to continue: " confirm
        ok=1
        if [[ "$confirm" != "YES" ]]; then
            log "Separate" "Cancelled - nothing changed"
            ok=0
        elif user_exists "$new_admin"; then
            if in_wheel "$new_admin"; then
                log "Admin account '$new_admin'" "Already exists - reusing it"
            else
                log "Separate" "Stopped - '$new_admin' already exists but isn't in wheel; pick another name"
                ok=0
            fi
        else
            useradd -m -G wheel -c "Administrator" "$new_admin"
            echo "Set the password for '$new_admin':"
            if passwd "$new_admin"; then
                log "Admin account '$new_admin'" "Created"
            else
                userdel -r "$new_admin" >/dev/null 2>&1
                log "Separate" "Stopped - setting the password failed, so '$new_admin' was removed again; '$demote_user' left unchanged"
                ok=0
            fi
        fi

        if [[ $ok -eq 1 ]]; then
            pw_state=$(passwd -S "$new_admin" 2>/dev/null | awk '{print $2}')
            if ! in_wheel "$new_admin"; then
                log "Separate" "Stopped - '$new_admin' isn't in wheel; '$demote_user' left unchanged"
            elif [[ "$pw_state" != "P" && "$pw_state" != "PS" ]]; then
                log "Separate" "Stopped - '$new_admin' has no usable password (passwd -S: ${pw_state:-unknown}); '$demote_user' left unchanged"
            elif ! sudo_grants_all "$new_admin"; then
                log "Separate" "Stopped - sudo doesn't grant '$new_admin' full rights (is '%wheel ALL=(ALL) ALL' in sudoers?); '$demote_user' left unchanged"
            elif ! in_wheel "$demote_user"; then
                log "'$demote_user' admin rights" "Already a standard user"
            else
                gpasswd -d "$demote_user" wheel >/dev/null
                if in_wheel "$demote_user"; then
                    log "'$demote_user' admin rights" "FAILED - still in wheel"
                else
                    log "'$demote_user' admin rights" "Removed from wheel - log out and back in to finish; use '$new_admin' for admin tasks"
                    if sudo_grants_all "$demote_user"; then
                        log "sudoers" "WARNING - a sudoers rule still gives '$demote_user' full sudo rights; check /etc/sudoers and /etc/sudoers.d"
                    fi
                fi
            fi
        fi
    fi
fi
#endregion

#region Summary
if [[ $REPORT -eq 1 ]]; then
    echo
    {
        printf 'Category\tSetting\tExpected\tFound\tStatus\n'
        printf '%s\n' "${REPORT_ROWS[@]}"
    } | column -t -s $'\t'

    mismatches=0
    for row in "${REPORT_ROWS[@]}"; do
        IFS=$'\t' read -r _ setting expected found status <<< "$row"
        if [[ "$status" == "MISMATCH" ]]; then
            mismatches=$((mismatches + 1))
            echo " - $setting: expected '$expected', found '$found'"
        fi
    done
    echo
    if [[ $mismatches -gt 0 ]]; then
        echo "$mismatches setting(s) do not match."
    else
        echo "The everyday account is a standard user and a separate admin account exists."
    fi
elif [[ ${#RESULTS[@]} -gt 0 ]]; then
    echo
    {
        printf 'Category\tAction\tStatus\n'
        printf '%s\n' "${RESULTS[@]}"
    } | column -t -s $'\t'
fi
#endregion

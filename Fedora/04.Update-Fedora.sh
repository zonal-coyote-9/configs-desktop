#!/bin/bash

# Script Name: Update-Fedora.sh
# Description: Updates packages and firmware for Fedora, then reboots if needed
# Author: Tsull
# Date: 04-11-2025
# Version: 1.1 (fixed the unclosed if/else and inverted needs-restarting check -
#          the same two bugs 01.Setup-Fedora.sh's changelog already documents
#          and fixed for its own reboot check)
# Usage: ./04.Update-Fedora.sh --run | --report   (no options shows help)
# Notes: Always seeking to improve.

print_usage() {
    echo "Usage: ./04.Update-Fedora.sh --run | --report"
    echo "  Updates dnf packages, Flatpak apps, uv tools and firmware (fwupdmgr), cleans the"
    echo "  package cache, removes orphaned packages, then reboots if one is needed."
    echo "  --run       Run the updates."
    echo "  --report    Show what's pending (updates, orphaned packages, reboot) without"
    echo "              installing or changing anything. Doesn't need sudo."
    echo "  -h, --help  Show this help. Running with no options also shows it."
}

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

#region Report (read-only - nothing is installed, refreshed or removed)
if [[ $REPORT -eq 1 ]]; then
    REPORT_ROWS=()
    report_row() {
        local status="OK"
        [[ "$3" != "$4" ]] && status="MISMATCH"
        REPORT_ROWS+=("$1"$'\t'"$2"$'\t'"$3"$'\t'"$4"$'\t'"$status")
    }

    echo "Checking for updates (this can take a minute)..."
    # check-update exits 0 = nothing pending, 100 = updates pending, anything else = failed.
    out=$(dnf check-update -q 2>/dev/null); rc=$?
    if [[ $rc -eq 0 || $rc -eq 100 ]]; then
        count=$(grep -cE '^\S+\.\S+\s+\S+\s+\S+' <<< "$out" || true)
    else
        count="check failed"
    fi
    report_row "dnf" "Pending package updates" "0" "$count"

    if command -v flatpak >/dev/null 2>&1; then
        count=$(flatpak remote-ls --updates 2>/dev/null | grep -c . || true)
        report_row "Flatpak" "Pending app updates" "0" "$count"
    fi

    if command -v uv >/dev/null 2>&1; then
        # Outdated tools are listed as "name v1.0 [latest: 1.1]". Ones installed from GitHub
        # aren't checked here, but the update itself does cover them.
        if out=$(uv tool list --outdated 2>/dev/null); then
            count=$(grep -cF '[latest:' <<< "$out" || true)
        else
            count="check failed"
        fi
        report_row "uv" "Outdated tools" "0" "$count"
    fi

    if command -v fwupdmgr >/dev/null 2>&1; then
        # Uses the firmware list fwupd last downloaded - refreshing it would change files.
        count=$(fwupdmgr get-updates --json 2>/dev/null | python3 -c '
import json, sys
try:
    print(sum(1 for d in json.load(sys.stdin).get("Devices", []) if d.get("Releases")))
except ValueError:
    print(0)
' 2>/dev/null || echo "check failed")
        report_row "Firmware" "Devices with firmware updates" "0" "$count"
    fi

    if out=$(dnf repoquery --unneeded -q 2>/dev/null); then
        count=$(grep -c . <<< "$out" || true)
    else
        count="check failed"
    fi
    report_row "dnf" "Orphaned packages (autoremove)" "0" "$count"

    if command -v needs-restarting >/dev/null 2>&1; then
        needs-restarting -r >/dev/null 2>&1 && reboot="no" || reboot="yes"
        report_row "Reboot" "Reboot needed" "no" "$reboot"
    else
        report_row "Reboot" "needs-restarting (dnf-utils) installed" "yes" "no"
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
    if [[ $mismatches -gt 0 ]]; then
        echo "$mismatches item(s) would change."
    else
        echo "Everything is up to date."
    fi
    exit 0
fi
#endregion

# Update everything
sudo dnf update -y

# Flatpak apps (most desktop apps from 01.Setup-Fedora.sh live here, not in dnf)
command -v flatpak >/dev/null 2>&1 && flatpak update -y --noninteractive

# Python command-line tools installed with uv
command -v uv >/dev/null 2>&1 && uv tool upgrade --all

# See what can be updated
sudo fwupdmgr get-devices

# Refresh the firmware database
sudo fwupdmgr refresh --force

# Check for updates
sudo fwupdmgr get-updates

# Apply them
sudo fwupdmgr update

# Clean package cache
sudo dnf clean all

# Remove orphaned packages
sudo dnf autoremove -y

# needs-restarting (from dnf-utils) isn't installed on a stock Fedora Workstation
# image - without it, the check below fails with "command not found" (exit 127),
# which is indistinguishable from "reboot needed" (exit 1).
command -v needs-restarting >/dev/null 2>&1 || sudo dnf install -y dnf-utils

# needs-restarting -r exit codes are the opposite of what you'd guess:
# 0 = reboot NOT needed, 1 = reboot IS needed.
if needs-restarting -r >/dev/null 2>&1; then
    echo "No reboot needed."
else
    echo "Reboot required. Rebooting now..."
    sudo reboot
fi


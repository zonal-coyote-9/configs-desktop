#!/usr/bin/env bash

# Script Name: 07.Setup-CyberTools-Fedora.sh
# Description: Installs cyber security tools (incident response, OSINT and security testing) on Fedora
# Usage: ./07.Setup-CyberTools-Fedora.sh --run | --install-all | --report
#        (run as your normal user - it sudos internally; no options shows help)
# Notes: Safe to re-run. Picking a downloaded tool again updates it.

set -uo pipefail

log() { echo "[$1] $2"; }

print_usage() {
    echo "Usage: ./07.Setup-CyberTools-Fedora.sh --run | --install-all | --report"
    echo "  Installs tools picked from a menu per category: Incident Response, OSINT,"
    echo "  Security Testing and Desktop Bookmarks."
    echo "  --run          Choose tools from the menus and install them."
    echo "  --install-all  Skip the menus and install every tool in every category."
    echo "  --report       Show which tools are installed (every tool in the catalog), without"
    echo "                 changing anything or asking for sudo."
    echo "  -h, --help     Show this help. Running with no options also shows it."
}

if [[ $# -eq 0 ]]; then
    print_usage
    exit 0
fi

INSTALL_ALL=0
REPORT=0
# Accept PowerShell-style switches too, so the same ones work on every platform:
# -InstallAll, -installall and --Install-All all mean --install-all.
SWITCHES=(--run --report --install-all --help)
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
        -h|--help) print_usage; exit 0 ;;
        *) echo "Unknown option: $1 (run with --help)" >&2; exit 1 ;;
    esac
    shift
done

#region Tool catalog
# Same tools as the Mac and Windows scripts where they exist, otherwise the closest
# equivalent. Wireshark is in 01.Setup-Fedora.sh, under Utilities.
# Each entry is "Name|kind|id", where kind is:
#   flatpak - installed from Flathub
#   dnf     - installed from Fedora's repos
#   osquery - osquery's own repo (added on demand)
#   msrepo  - space-separated packages from Microsoft's Fedora repo (added on demand)
#   uv      - Python command-line tool installed with uv, from PyPI unless the id is
#             "name@git+URL". Anything after the name is passed on as extra options.
#   github  - standalone program from a GitHub release (see github_tool_info)
#   psmodule - PowerShell module from the PowerShell Gallery (see ps_module_names)
#   links   - a folder of website shortcuts on the Desktop (see BOOKMARKS)
#   maltego / zimmerman / networkminer - downloaded from their makers' sites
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
    # Plaso breaks, or silently finds nothing, with library versions newer than itself, so
    # this holds everything at its 2026-10-27 release. Move the date when a newer one is out.
    "Plaso (timelines from many evidence sources)|uv|plaso --python 3.12 --exclude-newer 2026-10-28"
    "Hayabusa (hunt through Windows event logs)|github|Yamato-Security/hayabusa"
    "Chainsaw (search Windows event logs and other artefacts)|github|WithSecureLabs/chainsaw"
    "Foremost (recover files from disk images - counterpart to bulk_extractor)|dnf|foremost"
    "TestDisk and PhotoRec (recover partitions and files)|dnf|testdisk"
    "dc3dd (forensic disk imaging)|dnf|dc3dd"
    "Ghidra (in-depth reverse engineering)|flatpak|org.ghidra_sre.Ghidra"
    "Suricata (check network traffic against intrusion rules)|dnf|suricata"
    "MVT (check phones for spyware)|uv|mvt"
    "DB Browser for SQLite (browser and phone databases)|dnf|sqlitebrowser"
    "CyberChef (decode and untangle data)|github|gchq/CyberChef"
    "Lynis (audit this machine's security settings)|dnf|lynis"
    "MemProcFS (browse a memory capture like a drive)|github|ufrisk/MemProcFS"
    "YARA Forge rules (ready-made malware rules for YARA)|github|YARAHQ/yara-forge"
    "Hindsight (browser history timelines)|uv|pyhindsight"
    "extract-msg (read saved Outlook emails)|uv|extract-msg"
    "peepdf (suspicious PDF files)|uv|peepdf-3"
    "Dissect (search disk images for evidence)|uv|dissect-target[full]"
    "Acquire (collect evidence from a disk image)|uv|acquire"
    "UAC (collect evidence from this machine)|github|tclahr/uac"
    "GHex (hex editor - counterpart to HxD)|dnf|ghex"
    "Detect It Easy (identify unknown files)|flatpak|io.github.horsicq.detect-it-easy"
    "Microsoft-Extractor-Suite (collect Microsoft 365 and Entra logs)|psmodule|Microsoft-Extractor-Suite"
    "Monkey365 (review Microsoft 365, Entra and Azure settings)|psmodule|monkey365"
)
cat_osint=(
    "Maltego (link analysis)|maltego|maltego"
    "Sherlock (find a username across sites)|uv|sherlock-project"
    "Maigret (profile a username across sites)|uv|maigret"
    "GHunt (Google accounts)|uv|ghunt"
    # From GitHub: the theHarvester on PyPI is an abandoned 2019 copy.
    "theHarvester (emails, names and hosts for a domain)|uv|theharvester@git+https://github.com/laramies/theHarvester.git"
    "Amass (map a domain's internet-facing systems)|github|owasp-amass/amass"
    "Subfinder (find subdomains)|dnf|subfinder"
    "dnstwist (lookalike and phishing domains)|uv|dnstwist"
    # Shodan's tool still needs a module that newer setuptools removed.
    "Shodan (search internet-connected devices)|uv|shodan --with setuptools<81"
    "gowitness (screenshot websites)|github|sensepost/gowitness"
    "waybackpack (download Wayback Machine history)|uv|waybackpack"
    "Instaloader (Instagram posts and metadata)|uv|instaloader"
    "Tor Browser|flatpak|org.torproject.torbrowser-launcher"
    "Google Earth Pro (geolocation)|flatpak|com.google.EarthPro"
    "httpx (check which web servers are live)|github|projectdiscovery/httpx"
    "gallery-dl (download images from many sites)|uv|gallery-dl"
)
cat_testing=(
    "Burp Suite Community (intercept and test web traffic)|flatpak|net.portswigger.BurpSuite-Community"
    "ZAP (web app scanner)|flatpak|org.zaproxy.ZAP"
    "Nuclei (scan for known vulnerabilities)|dnf|nuclei"
    "sqlmap (SQL injection)|uv|sqlmap"
    "ffuf (find hidden web pages)|dnf|ffuf"
    "testssl.sh (check TLS settings)|dnf|testssl"
    "Hashcat (password recovery)|dnf|hashcat"
    "John the Ripper (password recovery)|dnf|john"
    "Trivy (scan containers and code for vulnerabilities)|dnf|trivy"
)
cat_bookmarks=(
    "VirusTotal, abuse.ch and other lookups|links|Threat Intelligence"
    "Online sandboxes and scanners|links|Malware and Phishing Analysis"
    "MITRE ATT&CK, LOLBAS, Sigma rules|links|Attack Techniques and Detection"
    "CVE lookups and known exploited flaws|links|Vulnerabilities"
    "Playbooks, guides and ransomware help|links|Incident Response"
    "People, domains and geolocation|links|OSINT"
    "Hands-on labs and practice cases|links|Training"
    "Security news and incident write-ups|links|News"
)

# Website shortcuts, one folder per group: "Group|Name|URL". The same list is in all three
# scripts.
BOOKMARKS=(
    "Threat Intelligence|VirusTotal|https://www.virustotal.com/"
    "Threat Intelligence|AbuseIPDB|https://www.abuseipdb.com/"
    "Threat Intelligence|AlienVault OTX|https://otx.alienvault.com/"
    "Threat Intelligence|MalwareBazaar|https://bazaar.abuse.ch/"
    "Threat Intelligence|ThreatFox|https://threatfox.abuse.ch/"
    "Threat Intelligence|URLhaus|https://urlhaus.abuse.ch/"
    "Threat Intelligence|GreyNoise|https://viz.greynoise.io/"
    "Threat Intelligence|Cisco Talos|https://talosintelligence.com/"
    "Threat Intelligence|Hunt.io|https://hunt.io/"
    "Threat Intelligence|Validin|https://www.validin.com/"
    "Threat Intelligence|ThreatHunt.app|https://threathunt.app/"
    "Malware and Phishing Analysis|ANY.RUN|https://app.any.run/"
    "Malware and Phishing Analysis|Hybrid Analysis|https://hybrid-analysis.com/"
    "Malware and Phishing Analysis|Joe Sandbox|https://www.joesandbox.com/"
    "Malware and Phishing Analysis|Triage|https://tria.ge/"
    "Malware and Phishing Analysis|urlscan.io|https://urlscan.io/"
    "Malware and Phishing Analysis|PhishTank|https://phishtank.org/"
    "Malware and Phishing Analysis|CyberChef|https://gchq.github.io/CyberChef/"
    "Malware and Phishing Analysis|Unprotect Project|https://unprotect.it/"
    "Attack Techniques and Detection|MITRE ATT&CK|https://attack.mitre.org/"
    "Attack Techniques and Detection|MITRE D3FEND|https://d3fend.mitre.org/"
    "Attack Techniques and Detection|LOLBAS|https://lolbas-project.github.io/"
    "Attack Techniques and Detection|GTFOBins|https://gtfobins.org/"
    "Attack Techniques and Detection|LOLDrivers|https://www.loldrivers.io/"
    "Attack Techniques and Detection|Sigma rules|https://github.com/SigmaHQ/sigma"
    "Attack Techniques and Detection|Detection.FYI|https://detection.fyi/"
    "Attack Techniques and Detection|KQL Search|https://www.kqlsearch.com/"
    "Vulnerabilities|CISA Known Exploited Vulnerabilities|https://www.cisa.gov/known-exploited-vulnerabilities-catalog"
    "Vulnerabilities|NVD|https://nvd.nist.gov/"
    "Vulnerabilities|CVE.org|https://www.cve.org/"
    "Vulnerabilities|EPSS|https://www.first.org/epss/"
    "Vulnerabilities|Exploit Database|https://www.exploit-db.com/"
    "Incident Response|NIST Incident Response|https://csrc.nist.gov/projects/incident-response"
    "Incident Response|NIST Cybersecurity Framework|https://www.nist.gov/cyberframework"
    "Incident Response|CISA StopRansomware|https://www.cisa.gov/stopransomware"
    "Incident Response|No More Ransom|https://www.nomoreransom.org/"
    "Incident Response|ID Ransomware|https://id-ransomware.malwarehunterteam.com/"
    "Incident Response|SANS DFIR posters and cheat sheets|https://www.sans.org/posters/"
    "Incident Response|Awesome Incident Response|https://github.com/meirwah/awesome-incident-response"
    "Incident Response|BlueTeam-Tools|https://github.com/A-poc/BlueTeam-Tools"
    "OSINT|OSINT Framework|https://osintframework.com/"
    "OSINT|Bellingcat Toolkit|https://bellingcat.gitbook.io/toolkit"
    "OSINT|IntelTechniques|https://inteltechniques.com/tools/"
    "OSINT|Have I Been Pwned|https://haveibeenpwned.com/"
    "OSINT|Shodan|https://www.shodan.io/"
    "OSINT|Censys|https://search.censys.io/"
    "OSINT|crt.sh certificate search|https://crt.sh/"
    "OSINT|DNSDumpster|https://dnsdumpster.com/"
    "OSINT|Wayback Machine|https://web.archive.org/"
    "OSINT|SunCalc|https://www.suncalc.org/"
    "Training|TryHackMe|https://tryhackme.com/"
    "Training|Hack The Box|https://www.hackthebox.com/"
    "Training|CyberDefenders|https://cyberdefenders.org/"
    "Training|LetsDefend|https://letsdefend.io/"
    "Training|KC7|https://kc7cyber.com/"
    "Training|Malware Traffic Analysis|https://www.malware-traffic-analysis.net/"
    "News|The DFIR Report|https://thedfirreport.com/"
    "News|BleepingComputer|https://www.bleepingcomputer.com/"
    "News|Krebs on Security|https://krebsonsecurity.com/"
    "News|SANS Internet Storm Center|https://isc.sans.edu/"
    "News|CISA Advisories|https://www.cisa.gov/news-events/cybersecurity-advisories"
    "News|The Hacker News|https://thehackernews.com/"
)
# The Desktop folder's name depends on the system language.
BOOKMARKS_DIR="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")/Cyber Bookmarks"

category_names=("Incident Response" "OSINT" "Security Testing" "Desktop Bookmarks")
category_arrays=(cat_ir cat_osint cat_testing cat_bookmarks)

# Tools that aren't in a repo: downloaded to TOOLS_DIR, with commands in BIN_DIR.
TOOLS_DIR="$HOME/.local/share/cyber-tools"
BIN_DIR="$HOME/.local/bin"

# Prints "command release-file-pattern" for a github entry on this machine's processor.
github_tool_info() {
    local arm=0
    [[ "$(uname -m)" == "aarch64" ]] && arm=1
    case "$1" in
        Velocidex/velociraptor) [[ $arm -eq 1 ]] && echo 'velociraptor -linux-arm64\.gz$' || echo 'velociraptor -linux-amd64\.gz$' ;;
        mandiant/capa) [[ $arm -eq 1 ]] && echo 'capa -linux-arm64\.zip$' || echo 'capa -v[0-9.]+-linux\.zip$' ;;
        sensepost/gowitness) [[ $arm -eq 1 ]] && echo 'gowitness -linux-arm64$' || echo 'gowitness -linux-amd64$' ;;
        owasp-amass/amass) [[ $arm -eq 1 ]] && echo 'amass _linux_arm64\.tar\.gz$' || echo 'amass _linux_amd64\.tar\.gz$' ;;
        projectdiscovery/httpx) [[ $arm -eq 1 ]] && echo 'httpx _linux_arm64\.zip$' || echo 'httpx _linux_amd64\.zip$' ;;
        # The musl build runs whatever Fedora's glibc version is.
        Yamato-Security/hayabusa) [[ $arm -eq 1 ]] && echo 'hayabusa -lin-aarch64-musl\.zip$' || echo 'hayabusa -lin-x64-musl\.zip$' ;;
        WithSecureLabs/chainsaw) echo 'chainsaw _all_platforms\+rules\.zip$' ;;
        gchq/CyberChef) echo 'cyberchef ^CyberChef_.*\.zip$' ;;
        ufrisk/MemProcFS) [[ $arm -eq 1 ]] && echo 'memprocfs -linux_aarch64-.*\.tar\.gz$' || echo 'memprocfs -linux_x64-.*\.tar\.gz$' ;;
        YARAHQ/yara-forge) echo 'yara-forge -rules-core\.zip$' ;;
        tclahr/uac) echo 'uac ^uac-.*\.tar\.gz$' ;;
        # Not in the menus: installed when a PowerShell module is picked. The rpm is Intel/AMD only.
        PowerShell/PowerShell) [[ $arm -eq 1 ]] && echo 'pwsh -linux-arm64\.tar\.gz$' || echo 'pwsh \.rh\.x86_64\.rpm$' ;;
    esac
}

# Some tools need the files released with them, so the whole download is kept. Prints the
# name of the program inside it, or nothing for tools that are a single program.
github_folder_program() {
    case "$1" in
        Yamato-Security/hayabusa) echo 'hayabusa-*-lin-*' ;;
        WithSecureLabs/chainsaw) echo "chainsaw_$(uname -m)-unknown-linux-gnu" ;;
        gchq/CyberChef) echo 'CyberChef_*.html' ;;   # a web page that runs offline
        ufrisk/MemProcFS) echo 'memprocfs' ;;
        YARAHQ/yara-forge) echo 'yara-rules-core.yar' ;;   # rules, not a program
        tclahr/uac) echo 'uac' ;;
        PowerShell/PowerShell) [[ "$(uname -m)" == "aarch64" ]] && echo 'pwsh' ;;
    esac
}

# Prints a PowerShell module's name and the other modules it needs but doesn't install by itself.
PS_MODULES_DIR="$HOME/.local/share/powershell/Modules"
ps_module_names() {
    echo "$1"
    case "$1" in
        # The last ones are the parts of Microsoft.Graph it uses. All of Microsoft.Graph is about 40 modules.
        Microsoft-Extractor-Suite) printf '%s\n' ExchangeOnlineManagement Az.Accounts \
            Microsoft.Graph.{Applications,Authentication,Groups,Identity.DirectoryManagement,Identity.SignIns,Mail,Security,Users} ;;
    esac
}

ps_modules_installed() {
    local module
    for module in $(ps_module_names "$1"); do
        [[ -d "$PS_MODULES_DIR/$module" ]] || return 1
    done
}
#endregion

if [[ $EUID -eq 0 ]]; then
    echo "Run this as your normal user, not as root/sudo directly - it calls sudo itself" >&2
    echo "for the steps that need it, and the other tools belong in your own account." >&2
    exit 1
fi
if ! command -v dnf >/dev/null 2>&1; then
    echo "dnf not found - this script is written for Fedora." >&2
    exit 1
fi

#region Report (read-only)
# There are no menus in a report, so it checks the whole catalog.
if [[ $REPORT -eq 1 ]]; then
    REPORT_ROWS=()
    # report_row CATEGORY SETTING EXPECTED FOUND [OK] - OK (1/0) overrides EXPECTED == FOUND.
    report_row() {
        local ok="${5:-}"
        [[ -z "$ok" ]] && { [[ "$3" == "$4" ]] && ok=1 || ok=0; }
        REPORT_ROWS+=("$1"$'\t'"$2"$'\t'"$3"$'\t'"$4"$'\t'"$([[ $ok -eq 1 ]] && echo OK || echo MISMATCH)")
    }
    installed() { [[ $1 -eq 0 ]] && echo installed || echo missing; }

    flatpaks=$(flatpak list --app --columns=application 2>/dev/null)
    uv_tools=$(uv tool list 2>/dev/null)
    for i in "${!category_names[@]}"; do
        apps_ref="${category_arrays[$i]}[@]"
        for entry in "${!apps_ref}"; do
            IFS='|' read -r name kind id <<< "$entry"
            case "$kind" in
                flatpak) grep -qx "$id" <<< "$flatpaks" ;;
                dnf|osquery) rpm -q "$id" >/dev/null 2>&1 ;;
                msrepo) read -ra pkgs <<< "$id"; rpm -q "${pkgs[@]}" >/dev/null 2>&1 ;;
                uv) grep -q "^${id%%[@ []*} " <<< "$uv_tools" ;;
                github) read -r tool_command _ <<< "$(github_tool_info "$id")"; [[ -x "$BIN_DIR/$tool_command" ]] ;;
                psmodule) ps_modules_installed "$id" ;;
                links) [[ -d "$BOOKMARKS_DIR/$id" ]] ;;
                maltego) rpm -q maltego >/dev/null 2>&1 ;;
                zimmerman) [[ -d "$TOOLS_DIR/zimmerman" ]] ;;
                networkminer) [[ -f "$TOOLS_DIR/NetworkMiner/NetworkMiner.exe" ]] ;;
            esac
            report_row "${category_names[$i]}" "$name" "installed" "$(installed $?)"
        done
    done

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

#region Tool selection
# Asked first, so everything after this runs unattended.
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

[[ $INSTALL_ALL -eq 1 ]] && log "Tools" "--install-all: installing every tool, no menus"
for i in "${!category_names[@]}"; do
    if [[ $INSTALL_ALL -eq 1 ]]; then
        select_all_apps "${category_arrays[$i]}"
    elif ! show_category_menu "${category_names[$i]}" "${category_arrays[$i]}"; then
        echo "Selection cancelled. Exiting."
        exit 1
    fi
done
if [[ ${#selected_apps[@]} -eq 0 ]]; then
    echo "Nothing selected."
    exit 0
fi

selected_flatpaks=()
selected_dnf=()
selected_msrepo=()
selected_uv=()
selected_github=()
selected_psmodule=()
selected_links=()
want_osquery=0
want_maltego=0
want_zimmerman=0
want_networkminer=0
for entry in "${selected_apps[@]}"; do
    IFS='|' read -r _ kind id <<< "$entry"
    case "$kind" in
        flatpak) selected_flatpaks+=("$id") ;;
        dnf) selected_dnf+=("$id") ;;
        msrepo) read -ra pkgs <<< "$id"; selected_msrepo+=("${pkgs[@]}") ;;
        uv) selected_uv+=("$id") ;;
        github) selected_github+=("$id") ;;
        psmodule) selected_psmodule+=("$id") ;;
        links) selected_links+=("$id") ;;
        osquery) want_osquery=1 ;;
        maltego) want_maltego=1 ;;
        zimmerman) want_zimmerman=1 ;;
        networkminer) want_networkminer=1 ;;
    esac
    # The scanner needs its updater to get virus definitions.
    [[ "$kind|$id" == "dnf|clamav" ]] && selected_dnf+=(clamav-freshclam)
done
#endregion

#region sudo keep-alive
# One password prompt up front, then keep sudo alive in the background for
# the rest of the run instead of prompting repeatedly.
# Bookmarks are only files on the Desktop, so they don't need it.
if [[ ${#selected_links[@]} -lt ${#selected_apps[@]} ]]; then
    sudo -v
    (
        while true; do
            sleep 60
            kill -0 "$$" 2>/dev/null || exit
            sudo -n true 2>/dev/null
        done
    ) &
    SUDO_KEEPALIVE_PID=$!
fi
trap '[[ -n "${SUDO_KEEPALIVE_PID:-}" ]] && kill "$SUDO_KEEPALIVE_PID" 2>/dev/null' EXIT
#endregion

#region Desktop bookmarks
# Saved as small web pages that go straight to the site, because GNOME opens Linux's own
# link files as text. Only adds or refreshes the ones listed here; anything else stays.
for group in "${selected_links[@]}"; do
    mkdir -p "$BOOKMARKS_DIR/$group"
    for entry in "${BOOKMARKS[@]}"; do
        IFS='|' read -r link_group name url <<< "$entry"
        [[ "$link_group" == "$group" ]] || continue
        printf '<!doctype html><meta charset="utf-8"><title>%s</title><meta http-equiv="refresh" content="0; url=%s"><a href="%s">%s</a>\n' \
            "$name" "$url" "$url" "$name" > "$BOOKMARKS_DIR/$group/$name.html"
    done
    log "Bookmarks" "$group saved to $BOOKMARKS_DIR"
done
#endregion

#region Flathub and Fedora packages
if [[ ${#selected_flatpaks[@]} -gt 0 ]]; then
    command -v flatpak >/dev/null 2>&1 || sudo dnf install -y flatpak
    flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
    flatpak install -y --noninteractive flathub "${selected_flatpaks[@]}"
fi
[[ ${#selected_dnf[@]} -gt 0 ]] && sudo dnf install -y --skip-unavailable "${selected_dnf[@]}"
#endregion

#region Tools from outside Fedora's repos (only if selected)
# A failure here is reported and the rest of setup carries on.

# Unpacks a whole release into TOOLS_DIR, replacing the previous version (old rules left
# behind would still be used), and adds a command that runs it.
install_tool_folder() {   # ARCHIVE COMMAND PROGRAM
    local archive="$1" cmd="$2" dir="$TOOLS_DIR/$2" program start
    rm -rf "$dir.new"
    mkdir -p "$dir.new" "$BIN_DIR" || return 1
    case "$archive" in
        *.tar.gz) tar xzf "$archive" -C "$dir.new" ;;
        *) unzip -qo "$archive" -d "$dir.new" ;;
    esac || return 1
    program=$(find "$dir.new" -type f -name "$3" | head -1)
    [[ -n "$program" ]] || { echo "The $cmd program isn't in its download" >&2; return 1; }
    chmod +x "$program"
    rm -rf "$dir"
    mv "$dir.new" "$dir" || return 1
    program="$dir/${program#"$dir.new/"}"
    case "$program" in
        *.html) start="exec xdg-open \"$program\"" ;;
        *.yar) start="exec yara -w \"$program\"" ;;   # rules: "yara-forge FILE" scans with them
        */uac) start="cd \"$(dirname "$program")\" && exec ./uac" ;;   # only runs from its own folder
        *) start="exec \"$program\"" ;;
    esac
    printf '#!/bin/sh\n%s "$@"\n' "$start" > "$BIN_DIR/$cmd"
    chmod +x "$BIN_DIR/$cmd"
}

install_github_tool() {
    local folder_program
    folder_program=$(github_folder_program "$1")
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
        if [[ "$name" == *.rpm ]]; then
            sudo dnf install -y "$tmp/$name"
        elif [[ -n "$folder_program" ]]; then
            install_tool_folder "$tmp/$name" "$cmd" "$folder_program"
        else
            case "$name" in
                *.zip) unzip -qo "$tmp/$name" "$cmd" -d "$tmp" ;;
                *.tar.gz) tar xzf "$tmp/$name" -C "$tmp" --strip-components=1 ;;
                *.gz) gunzip -c "$tmp/$name" > "$tmp/$cmd" ;;
                *) mv "$tmp/$name" "$tmp/$cmd" ;;
            esac &&
            mkdir -p "$BIN_DIR" && install -m 755 "$tmp/$cmd" "$BIN_DIR/$cmd"
        fi; then
        rm -rf "$tmp"
        [[ "$name" == *.rpm ]] && log "$cmd" "$tag installed" || log "$cmd" "$tag installed to $BIN_DIR"
    else
        rm -rf "$tmp"
        echo "$name: download failed or its checksum is missing or wrong" >&2
        return 1
    fi
}

install_ps_module() {
    local names
    command -v pwsh >/dev/null 2>&1 || [[ -x "$BIN_DIR/pwsh" ]] || install_github_tool PowerShell/PowerShell || return 1
    names=$(ps_module_names "$1" | sed "s/.*/'&'/" | paste -sd, -)
    PATH="$BIN_DIR:$PATH" pwsh -NoProfile -Command "\$ProgressPreference = 'SilentlyContinue'; Install-PSResource -Name $names -Repository PSGallery -Scope CurrentUser -TrustRepository -AcceptLicense"
    # Checked this way because it can print errors about a lookup that didn't matter.
    ps_modules_installed "$1" && log "$1" "installed - run pwsh to use it"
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
        dir="$TOOLS_DIR/zimmerman/$name"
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
    local tmp dir="$TOOLS_DIR/NetworkMiner"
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

# Maltego isn't in any repo. Its download has the version in its name, so look that up in
# Homebrew's catalog. The package isn't signed, so this relies on the HTTPS download.
install_maltego() {
    local version
    version=$(curl -fsSL https://formulae.brew.sh/api/cask/maltego.json |
        python3 -c 'import json, sys; print(json.load(sys.stdin)["version"])') || return 1
    [[ "$version" =~ ^[0-9.]+$ ]] || return 1
    # It needs Java but doesn't say so. Its maker recommends Java 17, which Fedora provides
    # through Adoptium's repo, switched off by default.
    sudo dnf install -y adoptium-temurin-java-repository &&
        sudo dnf config-manager setopt adoptium-temurin-java-repository.enabled=1 &&
        sudo dnf install -y temurin-17-jre || log "Maltego" "WARNING: Java 17 failed to install - Maltego won't start without Java"
    sudo dnf install -y --nogpgcheck "https://downloads.maltego.com/maltego-v4/linux/Maltego.v$version.rpm"
}

if [[ $want_maltego -eq 1 ]]; then
    install_maltego || log "Maltego" "WARNING: failed to install - get it from maltego.com/downloads"
fi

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
    sudo dnf install -y uv git   # git is for tools installed from their repository
    for package in "${selected_uv[@]}"; do
        read -ra uv_args <<< "$package"
        uv tool install "${uv_args[@]}" || log "$package" "WARNING: failed to install"
    done
fi

if [[ ${#selected_github[@]} -gt 0 || $want_zimmerman -eq 1 || $want_networkminer -eq 1 ]]; then
    sudo dnf install -y unzip
fi
# MemProcFS shows a memory capture as a drive through FUSE.
[[ " ${selected_github[*]} " == *" ufrisk/MemProcFS "* ]] && sudo dnf install -y fuse fuse-libs
for repo in "${selected_github[@]}"; do
    install_github_tool "$repo" || log "$repo" "WARNING: failed to install"
done
for module in "${selected_psmodule[@]}"; do
    install_ps_module "$module" || log "$module" "WARNING: failed to install"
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

echo
log "Done" "Cyber tools setup complete. Open a new terminal to use the command-line tools."

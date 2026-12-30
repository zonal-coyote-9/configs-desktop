#!/usr/bin/env python3
import argparse
import gzip
import hashlib
import io
import json
import os
import platform
import plistlib
import re
import shutil
import subprocess
import sys
import threading
import time
import urllib.request
import zipfile
from dataclasses import dataclass
from pathlib import Path

# Ask for the sudo password once up front, then keep sudo's credential cache fresh in
# the background until the script exits - some app installers need it. (Kept as a copy in
# each Mac script that needs it, so every script runs on its own.)
SUDO_REFRESH_SECONDS = 60


def start_sudo_keepalive():
    print("Some steps need administrator rights - enter your password once and the rest runs unattended.")
    if subprocess.run(["sudo", "-v"]).returncode != 0:
        sys.exit("sudo authentication failed - nothing was changed.")

    def refresh():
        while True:
            time.sleep(SUDO_REFRESH_SECONDS)
            subprocess.run(["sudo", "-n", "-v"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    # Daemon thread: it dies with the script, so the cache just ages out normally afterwards.
    threading.Thread(target=refresh, daemon=True).start()


BREW_PATHS = (Path("/opt/homebrew/bin/brew"), Path("/usr/local/bin/brew"))


@dataclass(frozen=True)
class App:
    name: str
    # "formula" or "cask" (Homebrew), or one of these:
    #   "tap"       - space-separated packages from a third-party Homebrew tap
    #   "uv"        - Python command-line tool from PyPI, installed with uv. Anything after the
    #                 name is passed to "uv tool install" as extra options.
    #   "github"    - standalone program from a GitHub release (see GITHUB_TOOLS)
    #   "psmodule"  - PowerShell module from the PowerShell Gallery (see PS_MODULE_EXTRAS)
    #   "zimmerman" - Eric Zimmerman's forensic tools
    #   "links"     - a folder of website shortcuts on the Desktop (see BOOKMARKS)
    kind: str
    id: str


# Tools that aren't in a package manager: downloaded to TOOLS_DIR, with commands in BIN_DIR.
TOOLS_DIR = Path.home() / ".local" / "share" / "cyber-tools"
BIN_DIR = Path.home() / ".local" / "bin"

# GitHub repo -> (command name, release file for Apple silicon, release file for Intel)
GITHUB_TOOLS = {
    "Velocidex/velociraptor": ("velociraptor", r"-darwin-arm64\.gz$", r"-darwin-amd64\.gz$"),
    "mandiant/capa": ("capa", r"-macos-arm64\.zip$", r"-macos\.zip$"),
    "sensepost/gowitness": ("gowitness", r"-darwin-arm64$", r"-darwin-amd64$"),
    "Yamato-Security/hayabusa": ("hayabusa", r"-mac-aarch64\.zip$", r"-mac-x64\.zip$"),
    "WithSecureLabs/chainsaw": ("chainsaw", r"_all_platforms\+rules\.zip$", r"_all_platforms\+rules\.zip$"),
    "gchq/CyberChef": ("cyberchef", r"^CyberChef_.*\.zip$", r"^CyberChef_.*\.zip$"),
    "ufrisk/MemProcFS": ("memprocfs", r"-macOS-.*\.zip$", r"-macOS-.*\.zip$"),
    "YARAHQ/yara-forge": ("yara-forge", r"-rules-core\.zip$", r"-rules-core\.zip$"),
    "horsicq/DIE-engine": ("die", r"_mac_portable_arm64_qt6\.zip$", r"_mac_portable_x86_64_qt6\.zip$"),
    "tclahr/uac": ("uac", r"^uac-.*\.tar\.gz$", r"^uac-.*\.tar\.gz$"),
    "ydkhatri/mac_apt": ("mac_apt", r"^mac_apt-macos-arm64\.zip$", r"^mac_apt-macos-x64\.zip$"),
}
# Ones that need the files released with them, so the whole download is kept:
# GitHub repo -> (program inside it for Apple silicon, for Intel)
GITHUB_FOLDERS = {
    "Yamato-Security/hayabusa": (r"^hayabusa-.*-mac-aarch64$", r"^hayabusa-.*-mac-x64$"),
    "WithSecureLabs/chainsaw": (r"^chainsaw_aarch64-apple-darwin$", r"^chainsaw_x86_64-apple-darwin$"),
    "gchq/CyberChef": (r"^CyberChef_.*\.html$", r"^CyberChef_.*\.html$"),  # a web page that runs offline
    "ufrisk/MemProcFS": (r"^memprocfs$", r"^memprocfs$"),
    "YARAHQ/yara-forge": (r"^yara-rules-core\.yar$", r"^yara-rules-core\.yar$"),  # rules, not a program
    "horsicq/DIE-engine": (r"^die$", r"^die$"),
    "tclahr/uac": (r"^uac$", r"^uac$"),
    "ydkhatri/mac_apt": (r"^mac_apt$", r"^mac_apt$"),
}

# Other modules a PowerShell module needs but doesn't install by itself.
PS_MODULES_DIR = Path.home() / ".local" / "share" / "powershell" / "Modules"
PS_MODULE_EXTRAS = {
    "Microsoft-Extractor-Suite": [
        "ExchangeOnlineManagement", "Az.Accounts",
        # The parts of Microsoft.Graph it uses. All of Microsoft.Graph is about 40 modules.
        "Microsoft.Graph.Applications",
        "Microsoft.Graph.Authentication",
        "Microsoft.Graph.Groups",
        "Microsoft.Graph.Identity.DirectoryManagement",
        "Microsoft.Graph.Identity.SignIns",
        "Microsoft.Graph.Mail",
        "Microsoft.Graph.Security",
        "Microsoft.Graph.Users",
    ],
}

ZIMMERMAN_URL = "https://tools.ericzimmermanstools.com"

# Same tools as the Fedora and Windows scripts where they exist, otherwise the closest
# equivalent. Wireshark is in 01.Setup-Mac.py, under Utilities.
CATEGORIES = [
    ("Incident Response", [
        App("Velociraptor (evidence collection and hunting)", "github", "Velocidex/velociraptor"),
        App("osquery (query system state with SQL)", "cask", "osquery"),
        App("Volatility 3 (memory forensics)", "uv", "volatility3"),
        App("YARA (match files against malware rules)", "formula", "yara"),
        App("capa (identify what a program can do)", "github", "mandiant/capa"),
        App("oletools (malicious Office files)", "uv", "oletools"),
        App("Cutter (reverse engineering)", "cask", "cutter"),
        App("ClamAV (malware scanner)", "formula", "clamav"),
        App("ExifTool (file metadata)", "formula", "exiftool"),
        App("Nmap (network discovery)", "formula", "nmap"),
        App("The Sleuth Kit (disk forensics)", "formula", "sleuthkit"),
        App("KnockKnock (persistence checks)", "cask", "knockknock"),
        App("Sysinternals for Mac (all available)", "tap",
            " ".join(f"microsoft/sysinternalstap/{t}" for t in ("procdump", "procexp", "zoomit", "jcd", "listent"))),
        App("Eric Zimmerman's tools (command-line ones)", "zimmerman", "ericzimmermanstools.com"),
        # NetworkMiner needs 32-bit Mono on a Mac, which macOS dropped in 10.15.
        App("Zeek (network forensics - counterpart to NetworkMiner)", "formula", "zeek"),
        # Plaso breaks, or silently finds nothing, with library versions newer than itself, so
        # this holds everything at its 2026-10-27 release. Move the date when a newer one is out.
        App("Plaso (timelines from many evidence sources)", "uv", "plaso --python 3.12 --exclude-newer 2026-10-28"),
        App("Hayabusa (hunt through Windows event logs)", "github", "Yamato-Security/hayabusa"),
        App("Chainsaw (search Windows event logs and other artefacts)", "github", "WithSecureLabs/chainsaw"),
        App("bulk_extractor (pull emails, URLs and more from disk images)", "formula", "bulk_extractor"),
        App("TestDisk and PhotoRec (recover partitions and files)", "formula", "testdisk"),
        App("dc3dd (forensic disk imaging)", "formula", "dc3dd"),
        App("Ghidra (in-depth reverse engineering)", "formula", "ghidra"),
        App("Suricata (check network traffic against intrusion rules)", "formula", "suricata"),
        App("MVT (check phones for spyware)", "uv", "mvt"),
        App("DB Browser for SQLite (browser and phone databases)", "cask", "db-browser-for-sqlite"),
        App("CyberChef (decode and untangle data)", "github", "gchq/CyberChef"),
        App("Lynis (audit this Mac's security settings)", "formula", "lynis"),
        App("MemProcFS (browse a memory capture like a drive)", "github", "ufrisk/MemProcFS"),
        App("YARA Forge rules (ready-made malware rules for YARA)", "github", "YARAHQ/yara-forge"),
        App("Hindsight (browser history timelines)", "uv", "pyhindsight"),
        App("extract-msg (read saved Outlook emails)", "uv", "extract-msg"),
        App("peepdf (suspicious PDF files)", "uv", "peepdf-3"),
        App("Dissect (search disk images for evidence)", "uv", "dissect-target[full]"),
        App("Acquire (collect evidence from a disk image)", "uv", "acquire"),
        App("UAC (collect evidence from this Mac)", "github", "tclahr/uac"),
        App("mac_apt (examine Mac disk images)", "github", "ydkhatri/mac_apt"),
        App("Hex Fiend (hex editor - counterpart to HxD)", "cask", "hex-fiend"),
        App("Detect It Easy (identify unknown files)", "github", "horsicq/DIE-engine"),
        App("Microsoft-Extractor-Suite (collect Microsoft 365 and Entra logs)", "psmodule", "Microsoft-Extractor-Suite"),
        App("Monkey365 (review Microsoft 365, Entra and Azure settings)", "psmodule", "monkey365"),
    ]),
    ("OSINT", [
        App("Maltego (link analysis)", "cask", "maltego"),
        App("Sherlock (find a username across sites)", "uv", "sherlock-project"),
        App("Maigret (profile a username across sites)", "uv", "maigret"),
        App("GHunt (Google accounts)", "uv", "ghunt"),
        App("theHarvester (emails, names and hosts for a domain)", "formula", "theharvester"),
        App("Amass (map a domain's internet-facing systems)", "formula", "amass"),
        App("Subfinder (find subdomains)", "formula", "subfinder"),
        App("dnstwist (lookalike and phishing domains)", "uv", "dnstwist"),
        # Shodan's tool still needs a module that newer setuptools removed.
        App("Shodan (search internet-connected devices)", "uv", "shodan --with setuptools<81"),
        App("gowitness (screenshot websites)", "github", "sensepost/gowitness"),
        App("waybackpack (download Wayback Machine history)", "uv", "waybackpack"),
        App("Instaloader (Instagram posts and metadata)", "uv", "instaloader"),
        App("Tor Browser", "cask", "tor-browser"),
        App("Google Earth Pro (geolocation)", "cask", "google-earth-pro"),
        App("httpx (check which web servers are live)", "formula", "httpx"),
        App("gallery-dl (download images from many sites)", "formula", "gallery-dl"),
    ]),
    ("Security Testing", [
        App("Burp Suite Community (intercept and test web traffic)", "cask", "burp-suite"),
        App("ZAP (web app scanner)", "cask", "zap"),
        App("Nuclei (scan for known vulnerabilities)", "formula", "nuclei"),
        App("sqlmap (SQL injection)", "formula", "sqlmap"),
        App("ffuf (find hidden web pages)", "formula", "ffuf"),
        App("testssl.sh (check TLS settings)", "formula", "testssl"),
        App("Hashcat (password recovery)", "formula", "hashcat"),
        App("John the Ripper (password recovery)", "formula", "john-jumbo"),
        App("Trivy (scan containers and code for vulnerabilities)", "formula", "trivy"),
    ]),
    ("Desktop Bookmarks", [
        App("VirusTotal, abuse.ch and other lookups", "links", "Threat Intelligence"),
        App("Online sandboxes and scanners", "links", "Malware and Phishing Analysis"),
        App("MITRE ATT&CK, LOLBAS, Sigma rules", "links", "Attack Techniques and Detection"),
        App("CVE lookups and known exploited flaws", "links", "Vulnerabilities"),
        App("Playbooks, guides and ransomware help", "links", "Incident Response"),
        App("People, domains and geolocation", "links", "OSINT"),
        App("Hands-on labs and practice cases", "links", "Training"),
        App("Security news and incident write-ups", "links", "News"),
    ]),
]

# Website shortcuts, one folder per group. The same list is in all three scripts.
BOOKMARKS_DIR = Path.home() / "Desktop" / "Cyber Bookmarks"
BOOKMARKS = {
    "Threat Intelligence": {
        "VirusTotal": "https://www.virustotal.com/",
        "AbuseIPDB": "https://www.abuseipdb.com/",
        "AlienVault OTX": "https://otx.alienvault.com/",
        "MalwareBazaar": "https://bazaar.abuse.ch/",
        "ThreatFox": "https://threatfox.abuse.ch/",
        "URLhaus": "https://urlhaus.abuse.ch/",
        "GreyNoise": "https://viz.greynoise.io/",
        "Cisco Talos": "https://talosintelligence.com/",
        "Hunt.io": "https://hunt.io/",
        "Validin": "https://www.validin.com/",
        "ThreatHunt.app": "https://threathunt.app/",
    },
    "Malware and Phishing Analysis": {
        "ANY.RUN": "https://app.any.run/",
        "Hybrid Analysis": "https://hybrid-analysis.com/",
        "Joe Sandbox": "https://www.joesandbox.com/",
        "Triage": "https://tria.ge/",
        "urlscan.io": "https://urlscan.io/",
        "PhishTank": "https://phishtank.org/",
        "CyberChef": "https://gchq.github.io/CyberChef/",
        "Unprotect Project": "https://unprotect.it/",
    },
    "Attack Techniques and Detection": {
        "MITRE ATT&CK": "https://attack.mitre.org/",
        "MITRE D3FEND": "https://d3fend.mitre.org/",
        "LOLBAS": "https://lolbas-project.github.io/",
        "GTFOBins": "https://gtfobins.org/",
        "LOLDrivers": "https://www.loldrivers.io/",
        "Sigma rules": "https://github.com/SigmaHQ/sigma",
        "Detection.FYI": "https://detection.fyi/",
        "KQL Search": "https://www.kqlsearch.com/",
    },
    "Vulnerabilities": {
        "CISA Known Exploited Vulnerabilities": "https://www.cisa.gov/known-exploited-vulnerabilities-catalog",
        "NVD": "https://nvd.nist.gov/",
        "CVE.org": "https://www.cve.org/",
        "EPSS": "https://www.first.org/epss/",
        "Exploit Database": "https://www.exploit-db.com/",
    },
    "Incident Response": {
        "NIST Incident Response": "https://csrc.nist.gov/projects/incident-response",
        "NIST Cybersecurity Framework": "https://www.nist.gov/cyberframework",
        "CISA StopRansomware": "https://www.cisa.gov/stopransomware",
        "No More Ransom": "https://www.nomoreransom.org/",
        "ID Ransomware": "https://id-ransomware.malwarehunterteam.com/",
        "SANS DFIR posters and cheat sheets": "https://www.sans.org/posters/",
        "Awesome Incident Response": "https://github.com/meirwah/awesome-incident-response",
        "BlueTeam-Tools": "https://github.com/A-poc/BlueTeam-Tools",
    },
    "OSINT": {
        "OSINT Framework": "https://osintframework.com/",
        "Bellingcat Toolkit": "https://bellingcat.gitbook.io/toolkit",
        "IntelTechniques": "https://inteltechniques.com/tools/",
        "Have I Been Pwned": "https://haveibeenpwned.com/",
        "Shodan": "https://www.shodan.io/",
        "Censys": "https://search.censys.io/",
        "crt.sh certificate search": "https://crt.sh/",
        "DNSDumpster": "https://dnsdumpster.com/",
        "Wayback Machine": "https://web.archive.org/",
        "SunCalc": "https://www.suncalc.org/",
    },
    "Training": {
        "TryHackMe": "https://tryhackme.com/",
        "Hack The Box": "https://www.hackthebox.com/",
        "CyberDefenders": "https://cyberdefenders.org/",
        "LetsDefend": "https://letsdefend.io/",
        "KC7": "https://kc7cyber.com/",
        "Malware Traffic Analysis": "https://www.malware-traffic-analysis.net/",
    },
    "News": {
        "The DFIR Report": "https://thedfirreport.com/",
        "BleepingComputer": "https://www.bleepingcomputer.com/",
        "Krebs on Security": "https://krebsonsecurity.com/",
        "SANS Internet Storm Center": "https://isc.sans.edu/",
        "CISA Advisories": "https://www.cisa.gov/news-events/cybersecurity-advisories",
        "The Hacker News": "https://thehackernews.com/",
    },
}


class SelectionCancelled(Exception):
    pass


def show_category_menu(category, apps):
    """Same menu as Setup-Windows.ps1: A = all, S or blank = skip, Q = quit, or a list like 1,3."""
    print()
    print(f"=== {category} ===")
    print("Select apps to install for this category.")
    print("  A = all apps")
    print("  S = skip this category")
    print("  Q = quit")
    for index, app in enumerate(apps, start=1):
        print(f"  {index}. {app.name} ({app.id})")

    selection = input("Enter selection (for example: 1,3 or A): ").strip().lower()
    if selection in ("", "s", "skip"):
        return []
    if selection in ("a", "all"):
        return list(apps)
    if selection in ("q", "quit"):
        raise SelectionCancelled

    selected = []
    for token in selection.split(","):
        token = token.strip()
        if not token:
            continue
        if token.isdigit() and 1 <= int(token) <= len(apps):
            selected.append(apps[int(token) - 1])
        else:
            print(f"Warning: ignoring invalid selection '{token}'.")
    return selected


def choose_apps(install_all=False):
    if install_all:
        print("--install-all: installing every tool, no menus.")
        return {name: list(apps) for name, apps in CATEGORIES}
    try:
        return {name: show_category_menu(name, apps) for name, apps in CATEGORIES}
    except SelectionCancelled:
        sys.exit("Selection cancelled. Exiting.")


def find_brew():
    for path in BREW_PATHS:
        if path.exists():
            return path
    on_path = shutil.which("brew")
    return Path(on_path) if on_path else None


def ensure_brew_on_path(brew):
    # Deliberately not parsed from 'brew shellenv' output: on macOS 14+ it emits an
    # 'eval "$(path_helper ...)"' call instead of a plain 'export PATH=', and even on
    # older macOS the PATH line contains unexpanded shell syntax ('${PATH+:$PATH}') -
    # both are meant for a shell's eval, not for a script to parse. We already know
    # brew's own bin/sbin dirs, so just prepend them directly.
    bin_dir = str(brew.parent)
    sbin_dir = str(brew.parent.parent / "sbin")
    path_dirs = os.environ.get("PATH", "").split(":") if os.environ.get("PATH") else []
    for d in (sbin_dir, bin_dir):
        if d not in path_dirs:
            path_dirs.insert(0, d)
    os.environ["PATH"] = ":".join(path_dirs)

    zprofile = Path.home() / ".zprofile"
    shellenv_line = f'eval "$({brew} shellenv)"'
    if not zprofile.exists() or shellenv_line not in zprofile.read_text():
        with zprofile.open("a") as f:
            f.write(f"{shellenv_line}\n")


def run(cmd):
    """Run a command; warn and continue on failure instead of aborting the whole script."""
    result = subprocess.run(cmd)
    if result.returncode != 0:
        print(f"Warning: {' '.join(cmd)} exited with status {result.returncode}")
    return result.returncode == 0


def download(url):
    request = urllib.request.Request(url, headers={"User-Agent": "setup-script"})
    with urllib.request.urlopen(request, timeout=120) as response:
        return response.read()


def ensure_bin_dir_on_path():
    BIN_DIR.mkdir(parents=True, exist_ok=True)
    if str(BIN_DIR) not in os.environ.get("PATH", "").split(":"):
        os.environ["PATH"] = f"{BIN_DIR}:{os.environ.get('PATH', '')}"
    zprofile = Path.home() / ".zprofile"
    line = 'export PATH="$HOME/.local/bin:$PATH"'
    if not zprofile.exists() or line not in zprofile.read_text():
        with zprofile.open("a") as f:
            f.write(f"{line}\n")


def write_program(path, content):
    """Swap the file in whole, so a copy that's running isn't modified underneath itself."""
    temp = path.with_name(path.name + ".new")
    temp.write_bytes(content)
    temp.chmod(0o755)
    temp.replace(path)


def launcher_script(target):
    """The command that starts a tool kept in its own folder."""
    if target.suffix == ".html":
        return f'#!/bin/sh\nexec open "{target}" "$@"\n'
    if target.suffix == ".yar":  # rules: "yara-forge FILE" scans with them
        return f'#!/bin/sh\nexec yara -w "{target}" "$@"\n'
    if target.name == "uac":  # only runs from its own folder
        return f'#!/bin/sh\ncd "{target.parent}" && exec ./uac "$@"\n'
    return f'#!/bin/sh\nexec "{target}" "$@"\n'


def install_tool_folder(repo, command, content):
    """Unpack a whole release into TOOLS_DIR, replacing the previous version (old rules
    left behind would still be used), and add a command that runs it."""
    folder = TOOLS_DIR / command
    unpacked = TOOLS_DIR / f"{command}.new"
    shutil.rmtree(unpacked, ignore_errors=True)
    unpacked.mkdir(parents=True)
    # macOS's tar also reads zips, and keeps the links and permissions inside Mac apps. It needs a
    # real file for that, not a stream.
    download_file = TOOLS_DIR / f"{command}.download"
    download_file.write_bytes(content)
    try:
        if subprocess.run(["/usr/bin/tar", "-xf", str(download_file), "-C", str(unpacked)]).returncode != 0:
            raise RuntimeError(f"couldn't unpack the {command} download")
    finally:
        download_file.unlink()
    pattern = GITHUB_FOLDERS[repo][0 if platform.machine() == "arm64" else 1]
    program = next((p for p in unpacked.rglob("*") if p.is_file() and re.search(pattern, p.name)), None)
    if not program:
        raise RuntimeError(f"the {command} program isn't in its download")
    program.chmod(0o755)
    if folder.exists():
        shutil.rmtree(folder)
    unpacked.rename(folder)
    target = folder / program.relative_to(unpacked)
    write_program(BIN_DIR / command, launcher_script(target).encode())


def install_github_tool(repo):
    command, arm_pattern, intel_pattern = GITHUB_TOOLS[repo]
    pattern = arm_pattern if platform.machine() == "arm64" else intel_pattern
    release = json.loads(download(f"https://api.github.com/repos/{repo}/releases/latest"))
    asset = next((a for a in release["assets"] if re.search(pattern, a["name"])), None)
    if not asset:
        raise RuntimeError(f"no Mac download in {repo} {release['tag_name']}")

    content = download(asset["browser_download_url"])
    # GitHub publishes a SHA-256 for each file; refuse anything that doesn't match it.
    if asset.get("digest") != f"sha256:{hashlib.sha256(content).hexdigest()}":
        raise RuntimeError(f"checksum missing or wrong for {asset['name']}")

    if repo in GITHUB_FOLDERS:
        ensure_bin_dir_on_path()
        install_tool_folder(repo, command, content)
        print(f"{command} {release['tag_name']} installed to {TOOLS_DIR / command}")
        return
    if asset["name"].endswith(".zip"):
        with zipfile.ZipFile(io.BytesIO(content)) as archive:
            program = archive.read(command)
    elif asset["name"].endswith(".gz"):
        program = gzip.decompress(content)
    else:
        program = content
    ensure_bin_dir_on_path()
    write_program(BIN_DIR / command, program)
    print(f"{command} {release['tag_name']} installed to {BIN_DIR}")


def install_zimmerman_tools():
    """The author's own downloader only handles Windows paths, so fetch the .NET builds
    directly. Windows-only programs are left out."""
    if not shutil.which("dotnet") and not run(["brew", "install", "dotnet"]):
        raise RuntimeError(".NET is needed to run these tools")
    page = download(ZIMMERMAN_URL).decode()
    urls = sorted(set(re.findall(r"https://download\.ericzimmermanstools\.com/net/[\w.-]+\.zip", page)))
    if not urls:
        raise RuntimeError(f"no downloads found on {ZIMMERMAN_URL}")

    ensure_bin_dir_on_path()
    installed, failed = [], []
    for url in urls:
        name = url.rsplit("/", 1)[1].removesuffix(".zip")
        if name == "VSCMount":  # mounts Windows volume shadow copies
            continue
        try:
            with zipfile.ZipFile(io.BytesIO(download(url))) as archive:
                configs = [n for n in archive.namelist() if n.endswith(".runtimeconfig.json")]
                if not configs or b"Microsoft.WindowsDesktop.App" in archive.read(configs[0]):
                    continue  # graphical, Windows only
                folder = TOOLS_DIR / "zimmerman" / name
                archive.extractall(folder)
        except (OSError, zipfile.BadZipFile) as e:
            print(f"Warning: {name}: {e}")
            failed.append(name)
            continue
        dll = folder / configs[0].replace(".runtimeconfig.json", ".dll")
        # Roll forward: the tools target .NET 10, and Homebrew's dotnet may be newer.
        launcher = f'#!/bin/sh\nDOTNET_ROLL_FORWARD=Major exec dotnet "{dll}" "$@"\n'
        write_program(BIN_DIR / name, launcher.encode())
        installed.append(name)
    print(f"Installed to {BIN_DIR}: {', '.join(installed)}")
    if failed:
        raise RuntimeError(f"couldn't download {', '.join(failed)}")


def missing_ps_modules(name):
    return [m for m in [name, *PS_MODULE_EXTRAS.get(name, [])] if not (PS_MODULES_DIR / m).is_dir()]


def install_ps_module(name):
    if not shutil.which("pwsh") and not run(["brew", "install", "powershell"]):
        raise RuntimeError("PowerShell is needed to run it")
    names = ", ".join(f"'{m}'" for m in [name, *PS_MODULE_EXTRAS.get(name, [])])
    subprocess.run(["pwsh", "-NoProfile", "-Command",
                    f"$ProgressPreference = 'SilentlyContinue'; Install-PSResource -Name {names} "
                    "-Repository PSGallery -Scope CurrentUser -TrustRepository -AcceptLicense"])
    # Checked this way because it can print errors about a lookup that didn't matter.
    missing = missing_ps_modules(name)
    if missing:
        raise RuntimeError(f"not installed: {', '.join(missing)}")
    print(f"{name} installed - run pwsh to use it")


def install_bookmarks(group):
    """Only adds or refreshes the shortcuts listed here; anything else in the folder stays."""
    folder = BOOKMARKS_DIR / group
    folder.mkdir(parents=True, exist_ok=True)
    for name, url in BOOKMARKS[group].items():
        (folder / f"{name}.webloc").write_bytes(plistlib.dumps({"URL": url}))
    print(f"{len(BOOKMARKS[group])} bookmarks saved to {folder}")


def install_app(app):
    if app.kind == "links":
        try:
            install_bookmarks(app.id)
            return True
        except OSError as e:
            print(f"Warning: {app.name}: {e}")
            return False
    if app.kind == "tap":
        return run(["brew", "install", *app.id.split()])
    if app.kind == "uv":
        if not shutil.which("uv") and not run(["brew", "install", "uv"]):
            return False
        ensure_bin_dir_on_path()
        return run(["uv", "tool", "install", *app.id.split()])
    if app.kind in ("github", "zimmerman", "psmodule"):
        try:
            if app.kind == "github":
                install_github_tool(app.id)
            elif app.kind == "psmodule":
                install_ps_module(app.id)
            else:
                install_zimmerman_tools()
            # It won't start without macFUSE, which shows the memory capture as a drive.
            if app.id == "ufrisk/MemProcFS":
                return run(["brew", "install", "--cask", "macfuse"])
            return True
        except (OSError, RuntimeError, KeyError, ValueError, zipfile.BadZipFile) as e:
            print(f"Warning: {app.name}: {e}")
            return False
    if app.kind == "formula":
        return run(["brew", "install", app.id])
    return run(["brew", "install", "--cask", app.id])


def install_selected(selected_by_category):
    failed = []
    for category, apps in selected_by_category.items():
        if not apps:
            print(f"Skipping {category}.")
            continue
        print(f"\nInstalling apps for {category}...")
        for app in apps:
            print(f"Installing {app.name}...")
            if not install_app(app):
                failed.append(app.name)

    if failed:
        print(f"\n{len(failed)} app(s) failed to install - review the output above and retry manually if needed:")
        for name in failed:
            print(f"  - {name}")


# ---------------------------------------------------------------------------
# Report - which tools are installed, without changing anything. There are no menus in a
# report, so it checks the whole catalog (what --install-all installs).
# ---------------------------------------------------------------------------

REPORT = []


def report_row(category, setting, expected, found, ok=None):
    """ok overrides the plain expected == found comparison when the match isn't exact."""
    if ok is None:
        ok = str(expected) == str(found)
    REPORT.append((category, setting, str(expected), str(found), "OK" if ok else "MISMATCH"))


def print_report():
    headers = ["Category", "Setting", "Expected", "Found", "Status"]
    widths = [max(len(h), *(len(r[i]) for r in REPORT)) for i, h in enumerate(headers)]
    print()
    for row in [headers, ["-" * w for w in widths], *REPORT]:
        print("  ".join(c.ljust(w) for c, w in zip(row, widths)).rstrip())
    mismatches = [r for r in REPORT if r[4] == "MISMATCH"]
    print()
    for r in mismatches:
        print(f" - [{r[0]}] {r[1]}: expected '{r[2]}', found '{r[3]}'")
    print(f"\n{len(mismatches)} item(s) would change." if mismatches else "Everything already matches.")


def _installed(cmd):
    """Names printed one per line by a listing command, or an empty set if it can't run."""
    try:
        result = subprocess.run(cmd, capture_output=True, text=True)
    except FileNotFoundError:
        return set()
    return {line.split()[0] for line in result.stdout.splitlines() if line.strip()}


def report_tools():
    brew = find_brew()
    report_row("Prerequisites", "Homebrew", "installed", "installed" if brew else "missing")
    brew_cmd = str(brew) if brew else "brew"
    formulae = _installed([brew_cmd, "list", "--formula", "-1"])
    casks = _installed([brew_cmd, "list", "--cask", "-1"])
    uv_tools = _installed(["uv", "tool", "list"])
    for category, apps in CATEGORIES:
        for app in apps:
            if app.kind == "tap":
                found = all(i.rsplit("/", 1)[1] in formulae | casks for i in app.id.split())
            elif app.kind == "uv":
                found = re.split(r"[ \[]", app.id)[0] in uv_tools
            elif app.kind == "github":
                found = (BIN_DIR / GITHUB_TOOLS[app.id][0]).exists()
            elif app.kind == "psmodule":
                found = not missing_ps_modules(app.id)
            elif app.kind == "links":
                found = (BOOKMARKS_DIR / app.id).is_dir()
            elif app.kind == "zimmerman":
                found = (TOOLS_DIR / "zimmerman").is_dir()
            else:
                found = app.id in (formulae if app.kind == "formula" else casks)
            report_row(category, app.name, "installed", "installed" if found else "missing")


def normalize_switches(parser, argv):
    """Accept PowerShell-style switches too, so the same ones work on every platform:
    -InstallAll, -installall and --Install-All all mean --install-all."""
    known = {o.replace("-", "").lower(): o for o in parser._option_string_actions if o.startswith("--")}
    result = []
    for arg in argv:
        name, equals, value = arg.partition("=")
        option = known.get(name.replace("-", "").lower()) if name.startswith("-") else None
        result.append(option + equals + value if option else arg)
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Installs cyber security tools picked from a menu per category: "
                                                 "Incident Response, OSINT, Security Testing and Desktop Bookmarks. Needs Homebrew, which "
                                                 "01.Setup-Mac.py installs. Run with no options to show this help.")
    parser.add_argument("--run", action="store_true", help="Choose tools from the menus and install them.")
    parser.add_argument("--install-all", action="store_true", dest="install_all",
                        help="Skip the menus and install every tool in every category.")
    parser.add_argument("--report", action="store_true",
                        help="Show which tools are installed (every tool in the catalog), without changing anything.")
    if len(sys.argv) == 1:
        parser.print_help()
        sys.exit(0)
    args = parser.parse_args(normalize_switches(parser, sys.argv[1:]))
    if args.report:
        report_tools()
        print_report()
        sys.exit(0)

    brew = find_brew()
    if not brew:
        sys.exit("Homebrew isn't installed - run 01.Setup-Mac.py first, or install it from brew.sh.")
    # Ask everything up front so the installs below can run unattended.
    selected = choose_apps(args.install_all)
    if not any(selected.values()):
        sys.exit("Nothing selected.")
    # Bookmarks are only files on the Desktop, so they don't need the password.
    if any(app.kind != "links" for apps in selected.values() for app in apps):
        start_sudo_keepalive()
    ensure_brew_on_path(brew)
    install_selected(selected)

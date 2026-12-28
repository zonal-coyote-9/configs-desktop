#!/usr/bin/env python3
import argparse
import gzip
import hashlib
import io
import json
import os
import platform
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
    #   "zimmerman" - Eric Zimmerman's forensic tools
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
    ]),
]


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


def install_app(app):
    if app.kind == "tap":
        return run(["brew", "install", *app.id.split()])
    if app.kind == "uv":
        if not shutil.which("uv") and not run(["brew", "install", "uv"]):
            return False
        ensure_bin_dir_on_path()
        return run(["uv", "tool", "install", *app.id.split()])
    if app.kind in ("github", "zimmerman"):
        try:
            install_github_tool(app.id) if app.kind == "github" else install_zimmerman_tools()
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
                found = app.id.split()[0] in uv_tools
            elif app.kind == "github":
                found = (BIN_DIR / GITHUB_TOOLS[app.id][0]).exists()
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
                                                 "Incident Response and OSINT. Needs Homebrew, which "
                                                 "01.Setup-Mac.py installs. Run with no options to show this help.")
    parser.add_argument("--run", action="store_true", help="Choose tools from the menus and install them.")
    parser.add_argument("--install-all", action="store_true", dest="install_all",
                        help="Skip the menus and install every tool in both categories.")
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
    start_sudo_keepalive()
    ensure_brew_on_path(brew)
    install_selected(selected)

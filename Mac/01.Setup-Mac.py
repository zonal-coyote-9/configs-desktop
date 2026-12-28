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
# the background until the script exits - so a long run never stops halfway to prompt
# again. Same approach as the keep-alive loop in Fedora/01.Setup-Fedora.sh. (Kept as a
# copy in each Mac script that needs it, so every script runs on its own.)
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


DEFAULT_NAME_PATTERN = re.compile(
    r".+[’']s (MacBook( Air| Pro| Neo)?|iMac|Mac mini|Mac Pro|Mac Studio|Mac)$", re.IGNORECASE
)

BREW_INSTALL_SCRIPT_URL = "https://raw.githubusercontent.com/Homebrew/install/master/install.sh"

BREW_PATHS = (Path("/opt/homebrew/bin/brew"), Path("/usr/local/bin/brew"))


@dataclass(frozen=True)
class App:
    name: str
    # "formula", "cask", "mas" (Mac App Store, by numeric ID), or one of these for tools
    # Homebrew's own catalog doesn't carry:
    #   "tap"       - space-separated packages from a third-party Homebrew tap
    #   "uv"        - Python command-line tool installed with uv, from PyPI unless the id
    #                 is "name @ git+URL"
    #   "github"    - standalone program from a GitHub release (see GITHUB_TOOLS)
    #   "zimmerman" - Eric Zimmerman's forensic tools
    kind: str
    id: str


# Tools that aren't in a package manager: downloaded to IR_TOOLS_DIR, with commands in BIN_DIR.
IR_TOOLS_DIR = Path.home() / ".local" / "share" / "ir-tools"
BIN_DIR = Path.home() / ".local" / "bin"

# GitHub repo -> (command name, release file for Apple silicon, release file for Intel)
GITHUB_TOOLS = {
    "Velocidex/velociraptor": ("velociraptor", r"-darwin-arm64\.gz$", r"-darwin-amd64\.gz$"),
    "mandiant/capa": ("capa", r"-macos-arm64\.zip$", r"-macos\.zip$"),
}

ZIMMERMAN_URL = "https://tools.ericzimmermanstools.com"


# Same categories and order as Setup-Windows.ps1, so an app lives in the same menu on
# every platform. Pick apps per category when the script starts.
CATEGORIES = [
    ("Comms", [
        App("Discord", "cask", "discord"),
        App("Slack", "cask", "slack"),
        App("Signal", "cask", "signal"),
        App("Microsoft Teams", "cask", "microsoft-teams"),
    ]),
    ("Media", [
        App("Spotify", "cask", "spotify"),
        App("foobar2000", "cask", "foobar2000"),
        App("VLC", "cask", "vlc"),
        App("Jellyfin Media Player", "cask", "jellyfin-media-player"),
        App("yt-dlp", "formula", "yt-dlp"),
    ]),
    ("Office Apps", [
        App("Microsoft 365 (Office)", "cask", "microsoft-office"),
        App("Microsoft AutoUpdate", "cask", "microsoft-auto-update"),
        App("Microsoft To Do", "mas", "1274495053"),
        App("Obsidian", "cask", "obsidian"),
    ]),
    ("Utilities", [
        App("Fastfetch", "formula", "fastfetch"),
        App("Proton Pass", "cask", "proton-pass"),
        App("Proton Mail Bridge", "cask", "proton-mail-bridge"),
        App("Proton VPN", "cask", "protonvpn"),
        App("Wireshark", "cask", "wireshark-app"),  # plain "wireshark" is the CLI-only formula
        App("Windows App", "mas", "1295203466"),
        App("Microsoft Edge", "cask", "microsoft-edge"),
        App("balenaEtcher", "cask", "etcher"),
        App("Raspberry Pi Imager", "cask", "raspberry-pi-imager"),
        App("Intune Company Portal", "cask", "intune-company-portal"),
        App("AltTab", "cask", "alt-tab"),
        App("Scroll Reverser", "cask", "scroll-reverser"),
        App("Vorssaint (menu bar keep-awake/monitor/mixer)", "cask", "vorssaint"),
        App("Smartcard Utility", "mas", "1444710309"),
        App("Controller for HomeKit", "mas", "1198176727"),
        App("Lulu Firewall", "cask", "lulu"),
        App("UTM (virtual machines)", "cask", "utm"),
        # This repo's own Functions folder. The GitHub address matters: the name alone would
        # be looked up on PyPI, where it isn't ours.
        App("Functions tools (genpass, genuser, group-downloads...)", "uv",
            "desktop-functions @ git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions"),
    ]),
    ("Cloud Storage", [
        App("Proton Drive", "cask", "proton-drive"),  # needed by 02.Configure-Mac.py --cloudstorage 'Proton Drive'
        App("OneDrive", "cask", "onedrive"),
    ]),
    ("Dev", [
        App("PowerShell", "formula", "powershell"),
        App("Azure CLI", "cask", "azure-cli"),
        App("Visual Studio Code", "cask", "visual-studio-code"),
        App(".NET Runtime", "formula", "dotnet"),
        App("AzCopy", "formula", "azcopy"),
        App("Azure Storage Explorer", "cask", "microsoft-azure-storage-explorer"),
        App("Royal TSX", "cask", "royal-tsx"),
    ]),
    ("Creative", [
        App("Adobe Acrobat Reader", "cask", "adobe-acrobat-reader"),
        App("Affinity", "cask", "affinity"),
        App("draw.io", "cask", "drawio"),
    ]),
    ("Others", [
        App("Steam", "cask", "steam"),
        App("Bambu Studio", "cask", "bambu-studio"),
        App("GeForce NOW", "cask", "nvidia-geforce-now"),
    ]),
    ("AI", [
        App("Claude", "cask", "claude"),
        App("Claude Code", "cask", "claude-code"),
        App("ChatGPT", "cask", "chatgpt"),
    ]),
    # Same tools as the Fedora and Windows scripts where they exist, otherwise the closest
    # equivalent. Wireshark is in Utilities.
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
    # Mac-only: modern CLI replacements picked up by ~/.bash_aliases/unix.sh. Each alias
    # there only turns on when its tool is installed, so skipping any of these is safe.
    ("CLI Tools", [
        App("eza (ls)", "formula", "eza"),
        App("bat (cat)", "formula", "bat"),
        App("btop (top)", "formula", "btop"),
        App("fd (find)", "formula", "fd"),
        App("dust (du)", "formula", "dust"),
        App("procs (ps)", "formula", "procs"),
        App("gping (ping)", "formula", "gping"),
        App("delta (diff pager)", "formula", "git-delta"),
    ]),
]

# Cricut Design Space isn't in Homebrew - install it from cricut.com/setup.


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
        print("--install-all: installing every app in every category, no menus.")
        return {name: list(apps) for name, apps in CATEGORIES}
    try:
        return {name: show_category_menu(name, apps) for name, apps in CATEGORIES}
    except SelectionCancelled:
        sys.exit("Selection cancelled. Exiting.")


def host_name_slug(name):
    """HostName/LocalHostName only allow letters, digits and hyphens - "Tim's MacBook Pro"
    becomes "tims-macbook-pro". The friendly ComputerName keeps whatever was typed."""
    return re.sub(r"[^a-z0-9]+", "-", name.lower().replace("'", "").replace("\u2019", "")).strip("-")[:63]


def set_computer_name(requested=None):
    result = subprocess.run(["scutil", "--get", "ComputerName"], capture_output=True, text=True)
    current = result.stdout.strip() if result.returncode == 0 else ""

    if requested:
        # Passed explicitly with --machine-name, so apply it even if the Mac was renamed before.
        compname = requested.strip()
    else:
        if current and not DEFAULT_NAME_PATTERN.match(current):
            print(f"Computer name already set to '{current}', skipping")
            return
        compname = input(f"Enter machine name [{current}]: ").strip() or current

    if not compname:
        print("Machine name can't be empty, skipping")
        return
    if compname == current:
        print(f"Keeping computer name '{current}'")
        return
    slug = host_name_slug(compname)
    if not slug:
        print(f"'{compname}' has no letters or digits to build a host name from, skipping")
        return

    run(["sudo", "scutil", "--set", "ComputerName", compname])
    run(["sudo", "scutil", "--set", "HostName", slug])
    run(["sudo", "scutil", "--set", "LocalHostName", slug])
    print(f"Computer name set to '{compname}' (network name '{slug}')")


def install_xcode_clt():
    result = subprocess.run(["xcode-select", "-p"], capture_output=True)
    if result.returncode == 0:
        print("Xcode Command Line Tools already installed, skipping")
        return

    print("Installing Xcode Command Line Tools - a system dialog will pop up, click through it.")
    # Not check=True: --install's exit status is unreliable across macOS versions even when
    # it successfully triggers the dialog, so treating a nonzero code here as fatal would
    # kill the script right after the dialog opens, before the install ever finishes.
    subprocess.run(["xcode-select", "--install"])

    print("Waiting for the install to finish (this can take several minutes)...")
    elapsed = 0
    while subprocess.run(["xcode-select", "-p"], capture_output=True).returncode != 0:
        time.sleep(5)
        elapsed += 5
        if elapsed % 60 == 0:
            print(f"  ... still waiting ({elapsed // 60} min)")
    print("Xcode Command Line Tools installed.")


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


def install_homebrew():
    brew = find_brew()
    if brew:
        print("Homebrew already installed, skipping install")
        ensure_brew_on_path(brew)
        return

    print("Installing Homebrew...")
    with urllib.request.urlopen(BREW_INSTALL_SCRIPT_URL) as response:
        install_script = response.read().decode()
    subprocess.run(["/bin/bash", "-c", install_script], check=True)

    brew = find_brew()
    if not brew:
        raise RuntimeError("Homebrew install finished but brew was not found")
    ensure_brew_on_path(brew)

    run(["brew", "update"])
    run(["brew", "upgrade"])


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
    else:
        program = gzip.decompress(content)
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
                folder = IR_TOOLS_DIR / "zimmerman" / name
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
        return run(["uv", "tool", "install", app.id])
    if app.kind in ("github", "zimmerman"):
        try:
            install_github_tool(app.id) if app.kind == "github" else install_zimmerman_tools()
            return True
        except (OSError, RuntimeError, KeyError, ValueError, zipfile.BadZipFile) as e:
            print(f"Warning: {app.name}: {e}")
            return False
    if app.kind == "formula":
        return run(["brew", "install", app.id])
    if app.kind == "cask":
        return run(["brew", "install", "--cask", app.id])
    if not shutil.which("mas"):
        print(f"mas not available, can't install {app.name}")
        return False
    return run(["mas", "install", app.id])


def install_selected(selected_by_category):
    # mas is only a prerequisite for App Store picks, so it's installed only when needed.
    if any(app.kind == "mas" for apps in selected_by_category.values() for app in apps):
        run(["brew", "install", "mas"])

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
# Report - compares this Mac with what setup would do, without changing anything.
# There are no menus in a report, so the apps checked are the whole catalog
# (what --install-all installs).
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


def _scutil_get(key):
    result = subprocess.run(["scutil", "--get", key], capture_output=True, text=True)
    return result.stdout.strip() if result.returncode == 0 else "(not set)"


def _installed(cmd):
    """Names printed one per line by a listing command, or an empty set if it can't run."""
    try:
        result = subprocess.run(cmd, capture_output=True, text=True)
    except FileNotFoundError:
        return set()
    return {line.split()[0] for line in result.stdout.splitlines() if line.strip()}


def report_setup(requested_name=None):
    current = _scutil_get("ComputerName")
    if requested_name:
        name = requested_name.strip()
        report_row("Computer name", "ComputerName", name, current)
        for key in ("HostName", "LocalHostName"):
            report_row("Computer name", key, host_name_slug(name), _scutil_get(key))
    else:
        report_row("Computer name", "ComputerName", "a name you chose (not the factory default)", current,
                   ok=not DEFAULT_NAME_PATTERN.match(current))

    clt = subprocess.run(["xcode-select", "-p"], capture_output=True).returncode == 0
    report_row("Prerequisites", "Xcode Command Line Tools", "installed", "installed" if clt else "missing")

    brew = find_brew()
    report_row("Prerequisites", "Homebrew", "installed", "installed" if brew else "missing")
    if brew:
        zprofile = Path.home() / ".zprofile"
        shellenv = f'eval "$({brew} shellenv)"'
        on_path = zprofile.exists() and shellenv in zprofile.read_text()
        report_row("Prerequisites", "Homebrew added to ~/.zprofile", "yes", "yes" if on_path else "no")

    brew_cmd = str(brew) if brew else "brew"
    formulae = _installed([brew_cmd, "list", "--formula", "-1"])
    casks = _installed([brew_cmd, "list", "--cask", "-1"])
    mas_ids = _installed(["mas", "list"]) if shutil.which("mas") else set()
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
                found = (IR_TOOLS_DIR / "zimmerman").is_dir()
            elif app.kind == "formula":
                found = app.id in formulae
            elif app.kind == "cask":
                found = app.id in casks
            else:
                found = app.id in mas_ids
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
    parser = argparse.ArgumentParser(description="First-run Mac setup: computer name, Xcode Command "
                                                 "Line Tools, Homebrew, then apps picked from a menu per category. "
                                                 "Run with no options to show this help.")
    parser.add_argument("--run", action="store_true",
                        help="Run setup, asking for anything not given on the command line.")
    parser.add_argument("--machine-name", metavar="NAME", dest="machine_name",
                        help="Computer name to set. If omitted, you're asked - but only while the Mac "
                             "still has its default name.")
    parser.add_argument("--install-all", action="store_true", dest="install_all",
                        help="Skip the app menus and install every app in every category.")
    parser.add_argument("--report", action="store_true",
                        help="Compare this Mac with what setup would do (every app in the catalog), "
                             "without changing anything. Add --machine-name to check a specific name.")
    if len(sys.argv) == 1:
        parser.print_help()
        sys.exit(0)
    args = parser.parse_args(normalize_switches(parser, sys.argv[1:]))
    if args.report:
        report_setup(args.machine_name)
        print_report()
        sys.exit(0)

    start_sudo_keepalive()
    set_computer_name(args.machine_name)
    # Ask everything up front so the long installs below can run unattended.
    selected = choose_apps(args.install_all)
    install_xcode_clt()
    install_homebrew()
    install_selected(selected)

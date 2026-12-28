#!/usr/bin/env python3
import argparse
import base64
import json
import os
import plistlib
import shutil
import subprocess
import sys
import tempfile
import threading
import time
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


TERMINAL_DIR = Path(__file__).resolve().parent / "Terminal"

RESTART_APPS = [
    "Activity Monitor",
    "Address Book",
    "Calendar",
    "cfprefsd",
    "Contacts",
    "Dock",
    "Finder",
    "Mail",
    "Messages",
    "Music",
    "Opera",
    "Photos",
    "Safari",
    "SizeUp",
    "Spectacle",
    "SystemUIServer",
    "Terminal",
    "TextEdit",
    "Transmission",
    "Tweetbot",
    "Twitter",
    "iCal",
]


def run(cmd):
    """Run a command; warn and continue on failure instead of aborting the whole script."""
    result = subprocess.run(cmd)
    if result.returncode != 0:
        print(f"Warning: {' '.join(cmd)} exited with status {result.returncode}")
    return result.returncode == 0


# ---------------------------------------------------------------------------
# Report mode (--report): every step compares the current value with the one it
# would set, instead of changing anything. No sudo, no prompts, no app restarts.
# ---------------------------------------------------------------------------

REPORT_MODE = False
CATEGORY = ""  # set by main() before each step, so report rows know where they came from
REPORT = []
_DOMAIN_CACHE = {}


def report_row(setting, expected, found, ok=None):
    """ok overrides the plain expected == found comparison when the match isn't exact."""
    if ok is None:
        ok = str(expected) == str(found)
    REPORT.append((CATEGORY, setting, str(expected), str(found), "OK" if ok else "MISMATCH"))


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
    print(f"\n{len(mismatches)} setting(s) would change." if mismatches else "Every setting already matches.")


def read_domain(domain, current_host=False):
    """A whole preferences domain as a dict (empty if it doesn't exist yet). Read-only."""
    cache_key = (domain, current_host)
    if cache_key not in _DOMAIN_CACHE:
        cmd = ["defaults"] + (["-currentHost"] if current_host else []) + ["export", domain, "-"]
        result = subprocess.run(cmd, capture_output=True)
        try:
            _DOMAIN_CACHE[cache_key] = plistlib.loads(result.stdout) if result.returncode == 0 else {}
        except Exception:
            _DOMAIN_CACHE[cache_key] = {}
    return _DOMAIN_CACHE[cache_key]


def _same_value(kind, expected, found):
    if found is None:
        return False
    try:
        if kind == "bool":
            return bool(found) == (str(expected).lower() in ("true", "1", "yes"))
        if kind == "int":
            return int(found) == int(expected)
        if kind == "float":
            return abs(float(found) - float(expected)) < 1e-6
    except (TypeError, ValueError):
        return False
    return str(found) == str(expected)


def _show(value):
    if value is None:
        return "(not set)"
    if isinstance(value, bool):
        return "true" if value else "false"
    return str(value)


def check_default(domain, key, kind, value, current_host=False):
    found = read_domain(domain, current_host).get(key)
    label = f"{Path(domain).name if domain.startswith('/') else domain} {key}"
    if current_host:
        label += " (this Mac)"
    report_row(label, value, _show(found), ok=_same_value(kind, value, found))
    return True


def write_dict_entry(domain, key, subkey, kind, value):
    """Merge one entry into a dictionary preference (defaults write ... -dict-add)."""
    if REPORT_MODE:
        found = (read_domain(domain).get(key) or {}).get(subkey)
        report_row(f"{domain} {key}.{subkey}", value, _show(found), ok=_same_value(kind, value, found))
        return True
    return run(["defaults", "write", domain, key, "-dict-add", subkey, f"-{kind}", str(value)])


def write_default(domain, key, kind, value, *, sudo=False, current_host=False):
    if REPORT_MODE:
        return check_default(domain, key, kind, value, current_host)
    cmd = []
    if sudo:
        cmd += ["sudo"]
    cmd.append("defaults")
    if current_host:
        cmd.append("-currentHost")
    cmd += ["write", domain, key, f"-{kind}", str(value)]
    return run(cmd)


def configure_startup_chime():
    # StartupMute=%01 to mute, %00 to turn back on
    if REPORT_MODE:
        result = subprocess.run(["nvram", "StartupMute"], capture_output=True, text=True)
        found = result.stdout.split("\t", 1)[1].strip() if result.returncode == 0 and "\t" in result.stdout else "(not set)"
        report_row("nvram StartupMute", "%01", found)
        return
    run(["sudo", "nvram", "StartupMute=%01"])


def configure_dock():
    write_default("com.apple.dock", "tilesize", "int", 48)
    write_default("com.apple.dock", "show-recents", "bool", "false")
    write_default("com.apple.dock", "show-process-indicators", "bool", "true")


def configure_finder():
    write_default("com.apple.finder", "ShowStatusBar", "bool", "true")
    write_default("NSGlobalDomain", "AppleShowAllExtensions", "bool", "true")
    write_default("com.apple.finder", "ShowPathbar", "bool", "true")
    write_default("com.apple.finder", "FXPreferredViewStyle", "string", "Nlsv")
    write_default("com.apple.finder", "_FXSortFoldersFirst", "bool", "true")
    write_default("com.apple.finder", "FXDefaultSearchScope", "string", "SCcf")
    write_default("com.apple.finder", "FXRemoveOldTrashItems", "bool", "true")
    write_default("com.apple.finder", "FXEnableExtensionChangeWarning", "bool", "false")
    write_default("NSGlobalDomain", "NSDocumentSaveNewDocumentsToCloud", "bool", "false")
    write_default("NSGlobalDomain", "NSToolbarTitleViewRolloverDelay", "float", 0)
    write_default("com.apple.finder", "WarnOnEmptyTrash", "bool", "false")
    # -dict-add (not -dict) so this merges into FXInfoPanesExpanded instead of replacing
    # it outright - a plain -dict would silently collapse any other Get Info panes you'd
    # expanded yourself (Comments, Name & Extension, Sharing & Permissions, etc.) back to
    # their default state, since -dict overwrites the whole stored dictionary.
    write_dict_entry("com.apple.finder", "FXInfoPanesExpanded", "General", "bool", "true")
    write_dict_entry("com.apple.finder", "FXInfoPanesExpanded", "OpenWith", "bool", "true")
    write_dict_entry("com.apple.finder", "FXInfoPanesExpanded", "Privileges", "bool", "true")
    # Avoid creating .DS_Store files on network or USB volumes
    write_default("com.apple.desktopservices", "DSDontWriteNetworkStores", "bool", "true")
    write_default("com.apple.desktopservices", "DSDontWriteUSBStores", "bool", "true")


FINDER_VIEW_SETTINGS_KEYS = [
    "StandardViewSettings",
    "FK_StandardViewSettings",
    "ICloudViewSettings",
    "SearchViewSettings",
    "FK_SearchViewSettings",
    "ComputerViewSettings",
    "TrashViewSettings",
]

# Skipped when hunting for .DS_Store files - slow to walk and never browsed in Finder
DS_STORE_SKIP_DIRS = {"node_modules", ".git", ".Trash"}


def _ds_store_files():
    """.DS_Store files the reset would delete (see reset_finder_view_settings)."""
    home = Path.home()
    keep = home / "Desktop/.DS_Store"
    for root in [home, home / "Library/Mobile Documents"]:
        for dirpath, dirnames, filenames in os.walk(root):
            current = Path(dirpath)
            dirnames[:] = [
                d for d in dirnames
                if d not in DS_STORE_SKIP_DIRS and current / d != home / "Library"
            ]
            if ".DS_Store" in filenames and current / ".DS_Store" != keep:
                yield current / ".DS_Store"


def reset_finder_view_settings():
    """Clear saved per-folder and default view settings so FXPreferredViewStyle applies everywhere."""
    if REPORT_MODE:
        saved = [k for k in FINDER_VIEW_SETTINGS_KEYS if k in read_domain("com.apple.finder")]
        report_row("Saved Finder view settings", "none", ", ".join(saved) or "none")
        report_row(".DS_Store files under your home folder (except Desktop)", "0", sum(1 for _ in _ds_store_files()))
        return
    # Finder's saved "Use as Defaults" view options. Deleting them drops Finder back to
    # the stock defaults, with FXPreferredViewStyle (list view) as the view style.
    for key in FINDER_VIEW_SETTINGS_KEYS:
        subprocess.run(["defaults", "delete", "com.apple.finder", key],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    # Each folder's own view settings live in the .DS_Store file inside it. ~/Library is
    # skipped apart from iCloud Drive; ~/Desktop/.DS_Store is kept so desktop icon
    # positions survive.
    removed = 0
    for ds_store in list(_ds_store_files()):
        try:
            ds_store.unlink()
            removed += 1
        except OSError:
            pass
    print(f"Removed {removed} .DS_Store files")

    # SIGKILL rather than a normal quit so Finder can't write its in-memory view settings
    # back out on the way down; launchd relaunches it straight away.
    subprocess.run(["killall", "-KILL", "Finder"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def configure_desktop():
    write_default("com.apple.finder", "_FXSortFoldersFirstOnDesktop", "bool", "true")


def configure_window_corners():
    # Smaller than Tahoe's default of 26 for less rounded window corners. Undocumented key.
    write_default("NSGlobalDomain", "NSConvolutionOverride1", "float", 10)
    # Revert to the traditional integrated sidebar instead of the floating appearance
    # that shipped alongside the rounder corners.
    write_default("NSGlobalDomain", "NSSplitViewItemSidebarDefaultsToFloatingAppearance", "bool", "false")


def configure_menu_bar():
    write_default("com.apple.menuextra.clock", "DateFormat", "string", "EEE d MMM HH:mm:ss")
    write_default("com.apple.menuextra.clock", "Show24Hour", "bool", "true")


def configure_time_format():
    # System-wide 24-hour time (System Settings > General > Date & Time > 24-hour time)
    write_default("NSGlobalDomain", "AppleICUForce24HourTime", "bool", "true")


def _container_writable(app, domain, key, kind, value):
    """Sandboxed apps keep their settings inside ~/Library/Containers, which macOS only lets
    this script write to when the terminal app has Full Disk Access. Try one real setting
    quietly; if it's refused, say so once instead of an error per setting."""
    result = subprocess.run(["defaults", "write", domain, key, f"-{kind}", str(value)],
                            capture_output=True)
    if result.returncode != 0:
        print(f"{app} settings not applied: give your terminal app Full Disk Access in "
              "System Settings > Privacy & Security > Full Disk Access, then re-run.")
    return result.returncode == 0


def configure_textedit():
    # TextEdit is sandboxed, so it reads prefs from its container rather than
    # ~/Library/Preferences. The container only exists after the first launch - before
    # that, defaults writes land in ~/Library/Preferences and TextEdit ignores them.
    # Launch it once in the background so the container exists.
    container = Path.home() / "Library/Containers/com.apple.TextEdit"
    if not container.exists() and not REPORT_MODE:
        run(["open", "-g", "-j", "-a", "TextEdit"])
        for _ in range(20):
            if container.exists():
                break
            time.sleep(0.5)
        subprocess.run(["killall", "TextEdit"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(1)

    if not REPORT_MODE and not _container_writable("TextEdit", "com.apple.TextEdit", "RichText", "bool", "false"):
        return
    write_default("com.apple.TextEdit", "RichText", "bool", "false")
    write_default("com.apple.TextEdit", "NSShowAppCentricOpenPanelInsteadOfUntitledFile", "bool", "false")


def configure_music():
    write_default("com.apple.Music", "userWantsPlaybackNotifications", "bool", "true")


def configure_mail():
    if not REPORT_MODE and not _container_writable("Mail", "com.apple.mail", "DisableReplyAnimations", "bool", "true"):
        return
    write_default("com.apple.mail", "DisableReplyAnimations", "bool", "true")
    write_default("com.apple.mail", "DisableSendAnimations", "bool", "true")
    write_dict_entry("com.apple.mail", "DraftsViewerAttributes", "DisplayInThreadedMode", "string", "yes")
    write_dict_entry("com.apple.mail", "DraftsViewerAttributes", "SortedDescending", "string", "yes")
    write_dict_entry("com.apple.mail", "DraftsViewerAttributes", "SortOrder", "string", "received-date")


def configure_safari():
    # Default search engine. Safari (and the system's "Search With..." menu) reads it from
    # the global NSPreferredWebServices dictionary, so this needs no Full Disk Access.
    provider = {"NSDefaultDisplayName": "DuckDuckGo", "NSProviderIdentifier": "com.duckduckgo"}
    if REPORT_MODE:
        found = (read_domain("NSGlobalDomain").get("NSPreferredWebServices") or {}).get(
            "NSWebServicesProviderWebSearch") or {}
        report_row("Safari search engine", provider["NSProviderIdentifier"],
                   _show(found.get("NSProviderIdentifier")))
    else:
        run(["defaults", "write", "NSGlobalDomain", "NSPreferredWebServices", "-dict-add",
             "NSWebServicesProviderWebSearch",
             "{" + " ".join(f'{k} = "{v}";' for k, v in provider.items()) + "}"])

    # Developer tools (Settings > Advanced > Show features for web developers). Safari is
    # sandboxed, so these live in its container and need Full Disk Access, like Mail.
    if not REPORT_MODE and not _container_writable("Safari", "com.apple.Safari", "IncludeDevelopMenu", "bool", "true"):
        return
    write_default("com.apple.Safari", "SearchProviderShortName", "string", "DuckDuckGo")
    write_default("com.apple.Safari", "IncludeDevelopMenu", "bool", "true")
    write_default("com.apple.Safari", "WebKitDeveloperExtrasEnabledPreferenceKey", "bool", "true")
    write_default("com.apple.Safari", "com.apple.Safari.ContentPageGroupIdentifier.WebKit2DeveloperExtrasEnabled",
                  "bool", "true")
    # Web Inspector ("Inspect Element") in other apps' web views too
    write_default("NSGlobalDomain", "WebKitDeveloperExtras", "bool", "true")


def configure_login_window():
    write_default("com.apple.loginwindow", "RetriesUntilHint", "int", 0)
    write_default("com.apple.loginwindow", "TALLogoutSavesState", "bool", "false")
    # Display a custom message on the login window. This is the built-in macOS
    # banner text and is the supported way to show a message to users.
    write_default("/Library/Preferences/com.apple.loginwindow", "LoginwindowText", "string",
                  "This Mac is managed by desktopconfigs.", sudo=True)
    # Reveal IP address, hostname, OS version, etc. when clicking the clock
    # on the login window. This isn't a typed value - "HostName" is the
    # literal sentinel defaults expects here, not a real hostname.
    write_default("/Library/Preferences/com.apple.loginwindow", "AdminHostInfo", "string", "HostName", sudo=True)


def configure_trackpad():
    # Enable tap to click for this user and for the login screen
    write_default("com.apple.driver.AppleBluetoothMultitouch.trackpad", "Clicking", "bool", "true")
    write_default("NSGlobalDomain", "com.apple.mouse.tapBehavior", "int", 1, current_host=True)
    write_default("NSGlobalDomain", "com.apple.mouse.tapBehavior", "int", 1)

    # Map bottom right corner to right-click
    write_default("com.apple.driver.AppleBluetoothMultitouch.trackpad", "TrackpadCornerSecondaryClick", "int", 2)
    write_default("com.apple.driver.AppleBluetoothMultitouch.trackpad", "TrackpadRightClick", "bool", "true")
    write_default("NSGlobalDomain", "com.apple.trackpad.trackpadCornerClickBehavior", "int", 1, current_host=True)
    write_default("NSGlobalDomain", "com.apple.trackpad.enableSecondaryClick", "bool", "true", current_host=True)


def configure_software_update():
    plist = "/Library/Preferences/com.apple.SoftwareUpdate.plist"
    write_default(plist, "AutomaticallyInstallMacOSUpdates", "bool", "true", sudo=True)
    write_default(plist, "AutomaticCheckEnabled", "bool", "true", sudo=True)
    write_default(plist, "AutomaticDownload", "bool", "true", sudo=True)
    write_default(plist, "CriticalUpdateInstall", "bool", "true", sudo=True)
    write_default(plist, "ConfigDataInstall", "bool", "true", sudo=True)
    write_default("/Library/Preferences/com.apple.commerce.plist", "AutoUpdate", "bool", "true", sudo=True)


def configure_printing():
    # Automatically quit the printer app once print jobs complete
    write_default("com.apple.print.PrintingPrefs", "Quit When Finished", "bool", "true")
    # Expand print panel by default
    write_default("NSGlobalDomain", "PMPrintingExpandedStateForPrint", "bool", "true")
    write_default("NSGlobalDomain", "PMPrintingExpandedStateForPrint2", "bool", "true")


def configure_multi_app_settings():
    # Always expand save dialog
    write_default("NSGlobalDomain", "NSNavPanelExpandedStateForSaveMode", "bool", "true")
    # Prevent Photos.app from opening when a device is plugged in
    write_default("com.apple.ImageCapture", "disableHotPlug", "bool", "true")


def configure_firewall():
    if REPORT_MODE:
        fw = "/usr/libexec/ApplicationFirewall/socketfilterfw"
        state = subprocess.run([fw, "--getglobalstate"], capture_output=True, text=True).stdout.lower()
        stealth = subprocess.run([fw, "--getstealthmode"], capture_output=True, text=True).stdout.lower()
        report_row("Application Firewall", "on", "on" if "enabled" in state else "off")
        report_row("Firewall stealth mode", "on", "on" if " on" in stealth or "enabled" in stealth else "off")
        return
    run(["sudo", "/usr/libexec/ApplicationFirewall/socketfilterfw", "--setglobalstate", "on"])
    run(["sudo", "/usr/libexec/ApplicationFirewall/socketfilterfw", "--setstealthmode", "on"])


def configure_misc():
    # Save to disk (not to iCloud) by default
    write_default("NSGlobalDomain", "NSDocumentSaveNewDocumentsToCloud", "bool", "false")
    # Enable full keyboard access for all controls, e.g. Tab in modal dialogs
    write_default("NSGlobalDomain", "AppleKeyboardUIMode", "int", 3)
    # Enable AirDrop over Ethernet and on unsupported Macs
    write_default("com.apple.NetworkBrowser", "BrowseAllInterfaces", "bool", "true")


def _file_state(source, dest):
    if not dest.exists():
        return "missing"
    return "same as repo" if dest.read_bytes() == source.read_bytes() else "different"


def install_dotfile(source, dest):
    if REPORT_MODE:
        report_row(str(dest).replace(str(Path.home()), "~"), "same as repo", _file_state(source, dest))
        return
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, dest)
    print(f"Installed {dest}")


def install_dotdir(source, dest, pattern="*.sh"):
    if REPORT_MODE:
        for f in sorted(source.glob(pattern)):
            install_dotfile(f, dest / f.name)
        return
    dest.mkdir(parents=True, exist_ok=True)
    for f in sorted(source.glob(pattern)):
        shutil.copyfile(f, dest / f.name)
    print(f"Installed {dest}/{pattern}")


def _terminal_profile_exists(name):
    return name in (read_domain("com.apple.Terminal").get("Window Settings") or {})


def install_terminal_profile(source, name):
    if REPORT_MODE:
        report_row(f"Terminal profile '{name}'", "installed",
                   "installed" if _terminal_profile_exists(name) else "missing")
        return
    plist = str(Path.home() / "Library/Preferences/com.apple.Terminal.plist")
    entry = f":Window Settings:{name}"
    # Delete first so re-running is idempotent instead of merging duplicate keys
    # into an already-populated profile; failure here just means it's not there yet.
    subprocess.run(
        ["/usr/libexec/PlistBuddy", "-c", f'Delete "{entry}"', plist],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    )
    if run(["/usr/libexec/PlistBuddy",
            "-c", f'Add "{entry}" dict',
            "-c", f'Merge {source} "{entry}"',
            plist]):
        print(f"Installed Terminal profile '{name}'")


# One Half Dark, the colour scheme shared by all three platforms. These are the same
# values as Windows Terminal's built-in "One Half Dark" scheme and
# Fedora/Terminal/One Half Dark.palette - change all three together.
PALETTE_NAME = "One Half Dark"
PALETTE = {
    "BackgroundColor": "#282C34",
    "TextColor": "#DCDFE4",
    "TextBoldColor": "#DCDFE4",
    "CursorColor": "#FFFFFF",
    "SelectionColor": "#474E5D",
    "ANSIBlackColor": "#282C34",
    "ANSIRedColor": "#E06C75",
    "ANSIGreenColor": "#98C379",
    "ANSIYellowColor": "#E5C07B",
    "ANSIBlueColor": "#61AFEF",
    "ANSIMagentaColor": "#C678DD",
    "ANSICyanColor": "#56B6C2",
    "ANSIWhiteColor": "#DCDFE4",
    "ANSIBrightBlackColor": "#5A6374",
    "ANSIBrightRedColor": "#E06C75",
    "ANSIBrightGreenColor": "#98C379",
    "ANSIBrightYellowColor": "#E5C07B",
    "ANSIBrightBlueColor": "#61AFEF",
    "ANSIBrightMagentaColor": "#C678DD",
    "ANSIBrightCyanColor": "#56B6C2",
    "ANSIBrightWhiteColor": "#DCDFE4",
}
# First font that exists wins. SF Mono is Terminal's own default font.
PALETTE_FONTS = ["SFMono-Regular", "Menlo-Regular"]
PALETTE_FONT_SIZE = 12

# Terminal.app stores each colour and the font as an archived NSColor/NSFont. JavaScript
# for Automation (built into macOS) can make those archives, so no extra tools are needed.
ARCHIVE_COLORS_JS = r"""
ObjC.import('AppKit');
function run(argv) {
    const spec = JSON.parse(argv[0]);
    const archive = obj => ObjC.unwrap(
        $.NSKeyedArchiver.archivedDataWithRootObjectRequiringSecureCodingError(obj, false, null)
            .base64EncodedStringWithOptions(0));
    const out = {};
    for (const key in spec.colors) {
        const hex = spec.colors[key];
        const part = i => parseInt(hex.substr(i, 2), 16) / 255;
        out[key] = archive($.NSColor.colorWithSRGBRedGreenBlueAlpha(part(1), part(3), part(5), 1));
    }
    for (const name of spec.fonts) {
        const font = $.NSFont.fontWithNameSize(name, spec.fontSize);
        if (!font.isNil()) { out.Font = archive(font); break; }
    }
    return JSON.stringify(out);
}
"""


def install_palette_profile():
    """Create the "One Half Dark" Terminal profile and make it the default for new windows."""
    if REPORT_MODE:
        # Only checks that the profile exists - its colours aren't compared one by one.
        install_terminal_profile(None, PALETTE_NAME)
        write_default("com.apple.Terminal", "Default Window Settings", "string", PALETTE_NAME)
        write_default("com.apple.Terminal", "Startup Window Settings", "string", PALETTE_NAME)
        return
    spec = {"colors": PALETTE, "fonts": PALETTE_FONTS, "fontSize": PALETTE_FONT_SIZE}
    with tempfile.TemporaryDirectory() as tmp:
        script = Path(tmp) / "archive.js"
        script.write_text(ARCHIVE_COLORS_JS)
        result = subprocess.run(["osascript", "-l", "JavaScript", str(script), json.dumps(spec)],
                                capture_output=True, text=True)
        if result.returncode != 0:
            print(f"Warning: couldn't build the '{PALETTE_NAME}' Terminal profile: {result.stderr.strip()}")
            return

        profile = {
            "name": PALETTE_NAME,
            "type": "Window Settings",
            "ProfileCurrentVersion": 2.07,
            "FontAntialias": True,
        }
        for key, encoded in json.loads(result.stdout).items():
            profile[key] = base64.b64decode(encoded)

        # No spaces in the file name: install_terminal_profile passes it to PlistBuddy unquoted.
        profile_file = Path(tmp) / "palette.terminal"
        with open(profile_file, "wb") as f:
            plistlib.dump(profile, f)
        install_terminal_profile(profile_file, PALETTE_NAME)

    write_default("com.apple.Terminal", "Default Window Settings", "string", PALETTE_NAME)
    write_default("com.apple.Terminal", "Startup Window Settings", "string", PALETTE_NAME)


def configure_terminal():
    # Enable "focus follows mouse" for Terminal.app and all X11 apps
    write_default("com.apple.terminal", "FocusFollowsMouse", "bool", "true")
    write_default("org.x.X11", "wm_ffm", "bool", "true")

    install_dotfile(TERMINAL_DIR / ".zshrc", Path.home() / ".zshrc")
    install_dotdir(TERMINAL_DIR / ".bash_aliases", Path.home() / ".bash_aliases")
    install_dotfile(
        TERMINAL_DIR / "Microsoft.PowerShell_profile.ps1",
        Path.home() / ".config/powershell/Microsoft.PowerShell_profile.ps1",
    )
    install_terminal_profile(TERMINAL_DIR / "PowerShell.terminal", "PowerShell")
    install_palette_profile()


# ---------------------------------------------------------------------------
# Folder redirection - move Desktop/Documents/Downloads into a cloud storage
# folder and leave symlinks behind, so they sync. Optional: --cloudstorage NAME,
# or you're asked (Enter = skip).
# ---------------------------------------------------------------------------

CLOUD_PROVIDERS = ["Proton Drive", "iCloud Drive"]

# local folder name -> path relative to the cloud storage root. Downloads lives
# inside Documents in the cloud - the same layout as the Windows script, and as
# folders redirected by earlier versions, so existing cloud folders stay put.
REDIRECTIONS = {
    "Desktop": "Desktop",
    "Documents": "Documents",
    "Downloads": "Documents/Downloads",
}


def parse_cloud_provider(value):
    """Match --cloudstorage loosely: 'Proton Drive', 'protondrive', 'proton', 'icloud', 'none'..."""
    key = value.lower().replace(" ", "").replace("-", "")
    if key in ("none", "skip", "no"):
        return None
    for provider in CLOUD_PROVIDERS:
        name = provider.lower().replace(" ", "")
        if key in (name, name.removesuffix("drive")):
            return provider
    choices = ", ".join(f"'{p}'" for p in CLOUD_PROVIDERS)
    raise argparse.ArgumentTypeError(f"unknown cloud storage '{value}' - use {choices} or 'None'")


def prompt_for_provider():
    while True:
        print("\nRedirect Desktop/Documents/Downloads into cloud storage?")
        print("  0) None - leave the folders where they are")
        for number, provider in enumerate(CLOUD_PROVIDERS, start=1):
            print(f"  {number}) {provider}")
        choice = input("Choice [0]: ").strip() or "0"
        if choice == "0":
            return None
        if choice.isdigit() and 1 <= int(choice) <= len(CLOUD_PROVIDERS):
            return CLOUD_PROVIDERS[int(choice) - 1]
        print(f"Invalid selection: {choice!r}.", file=sys.stderr)


def find_cloud_root(provider, home):
    """The provider's local sync folder, or None if it isn't there (app not installed/signed in)."""
    cloud_storage = home / "Library" / "CloudStorage"
    if provider == "Proton Drive":
        # Current versions sync to ~/Library/CloudStorage/ProtonDrive-<account>-folder.
        candidates = [cloud_storage / "ProtonDrive", cloud_storage / "Proton Drive", home / "Proton Drive"]
        if cloud_storage.exists():
            candidates += sorted(cloud_storage.glob("*Proton*"))
    else:
        candidates = [home / "Library" / "Mobile Documents" / "com~apple~CloudDocs", home / "iCloud Drive"]

    for candidate in candidates:
        if candidate.is_dir():
            return candidate
    return None


PRIVACY_HINT = ("give your terminal app access in System Settings > Privacy & Security > "
                "Files and Folders (or Full Disk Access), then re-run")


FINDER_METADATA = {".localized", ".DS_Store"}


def _acl_entries(path):
    """The folder's access-control entries, e.g. ['group:everyone deny delete'].

    macOS puts that one on ~/Desktop and ~/Documents so they can't be deleted by accident -
    it has to come off before the folder can be replaced with a link."""
    result = subprocess.run(["/bin/ls", "-led", str(path)], capture_output=True, text=True)
    entries = []
    for line in result.stdout.splitlines()[1:]:
        number, _, entry = line.strip().partition(": ")
        if number.isdigit() and entry:
            entries.append(entry)
    return entries


def _restore_acl(path, entries):
    for entry in entries:
        subprocess.run(["chmod", "+a", entry, str(path)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def redirect_folder(name, cloud_relative_path, home, cloud_root):
    local = home / name
    cloud = cloud_root / cloud_relative_path

    if REPORT_MODE:
        if local.is_symlink():
            found = f"link to {os.readlink(local)}"
        elif local.is_dir():
            try:
                found = f"local folder ({sum(1 for _ in local.iterdir())} items)"
            except PermissionError:
                found = "local folder (can't read it - " + PRIVACY_HINT.split(", then")[0] + ")"
        else:
            found = "missing" if not local.exists() else "not a folder"
        found = found.replace(str(home), "~")
        report_row(f"~/{name}", f"link to {str(cloud).replace(str(home), '~')}", found,
                   ok=local.is_symlink() and local.resolve() == cloud.resolve())
        return

    if local.is_symlink():
        print(f"{local} is already a symlink, skipping")
        return
    if local.exists() and not local.is_dir():
        print(f"{local} exists but isn't a directory, skipping", file=sys.stderr)
        return

    # Check the folder can be read before anything moves: macOS blocks Desktop and Documents
    # for apps you haven't given access to.
    try:
        items = list(local.iterdir()) if local.is_dir() else []
    except PermissionError:
        print(f"Skipping {local}: macOS didn't let this script read it - {PRIVACY_HINT}", file=sys.stderr)
        return

    cloud.mkdir(parents=True, exist_ok=True)

    acl = []
    if local.is_dir():
        print(f"Moving {len(items)} item(s) from {local} to {cloud}")
        for item in items:
            dest = cloud / item.name
            if dest.exists() or dest.is_symlink():
                # Finder's own bookkeeping files: the cloud folder's copy will do.
                if item.name in FINDER_METADATA and item.is_file() and not item.is_symlink():
                    item.unlink()
                    continue
                print(f"Skipping {item.name}: already exists at {dest}", file=sys.stderr)
                continue
            try:
                shutil.move(str(item), str(dest))
            except OSError as e:
                print(f"Couldn't move {item.name}: {e}", file=sys.stderr)

        remaining = list(local.iterdir())
        if remaining:
            print(
                f"Refusing to remove {local}: {len(remaining)} item(s) could not be moved "
                "(see above); the folder stays where it is with those files inside",
                file=sys.stderr,
            )
            return

        # The folder is empty now. Lift macOS's "deny delete" protection so it can be replaced
        # with a link; it's put back if anything below fails.
        acl = _acl_entries(local)
        if acl:
            subprocess.run(["chmod", "-N", str(local)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        print(f"Removing {local}")
        try:
            local.rmdir()
        except OSError as e:
            _restore_acl(local, acl)
            print(f"Couldn't remove {local} ({e}). Its files are already in {cloud}; the local "
                  f"folder is left empty. Remove it and run: ln -s '{cloud}' '{local}'", file=sys.stderr)
            return

    print(f"Linking {local} -> {cloud}")
    try:
        local.symlink_to(cloud)
    except OSError as e:
        # Put an empty folder back (with its protection) so apps that expect it still work.
        local.mkdir(exist_ok=True)
        _restore_acl(local, acl)
        print(f"Couldn't link {local} to {cloud} ({e}). Its files are in {cloud}; an empty "
              f"{local} was put back.", file=sys.stderr)


def configure_folder_redirection(provider):
    if provider is None:
        print("Folder redirection: skipped")
        return

    home = Path.home()
    cloud_root = find_cloud_root(provider, home)
    if REPORT_MODE and cloud_root is None:
        report_row(f"{provider} sync folder", "found", "not found - install, sign in and sync first")
        return
    if cloud_root is None:
        # Moving files into a folder the sync app isn't watching would just strand them
        # locally under a misleading name, so don't create one - wait for the real thing.
        print(f"Folder redirection: {provider}'s sync folder wasn't found - install {provider}, sign "
              f"in and let it finish setting up, then re-run with --cloudstorage '{provider}'")
        return

    print(f"Folder redirection: {provider} at {cloud_root}")
    for name, cloud_relative_path in REDIRECTIONS.items():
        # One folder failing mustn't stop the others, or the app restarts after this.
        try:
            redirect_folder(name, cloud_relative_path, home, cloud_root)
        except OSError as e:
            print(f"Couldn't redirect ~/{name}: {e}", file=sys.stderr)


def restart_apps(apps):
    for app in apps:
        subprocess.run(
            ["killall", app], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False
        )


STEPS = [
    ("Startup chime", configure_startup_chime),
    ("Dock", configure_dock),
    ("Finder", configure_finder),
    ("Finder", reset_finder_view_settings),
    ("Desktop", configure_desktop),
    ("Look and feel", configure_window_corners),
    ("Menu bar", configure_menu_bar),
    ("Look and feel", configure_time_format),
    ("TextEdit", configure_textedit),
    ("Music", configure_music),
    ("Mail", configure_mail),
    ("Safari", configure_safari),
    ("Misc", configure_misc),
    ("Trackpad", configure_trackpad),
    ("Software update", configure_software_update),
    ("Printing", configure_printing),
    ("Misc", configure_multi_app_settings),
    ("Firewall", configure_firewall),
    ("Login window", configure_login_window),
    ("Terminal", configure_terminal),
]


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
    parser = argparse.ArgumentParser(description="First-run Mac preference tweaks, plus optional "
                                                 "redirection of Desktop/Documents/Downloads into cloud storage. "
                                                 "Run with no options to show this help.")
    parser.add_argument("--run", action="store_true",
                        help="Apply the settings, asking about cloud storage unless --cloudstorage is given.")
    parser.add_argument("--cloudstorage", "--cloud-storage", metavar="NAME", type=parse_cloud_provider,
                        default=argparse.SUPPRESS,
                        help="Move Desktop/Documents/Downloads into this provider's sync folder: "
                             "'Proton Drive', 'iCloud Drive', or 'None' to skip. "
                             "If omitted, you're asked.")
    parser.add_argument("--report", action="store_true",
                        help="Compare every setting with what this script would set, without changing "
                             "anything. Folder redirection is only checked when --cloudstorage is given.")
    if len(sys.argv) == 1:
        parser.print_help()
        sys.exit(0)
    args = parser.parse_args(normalize_switches(parser, sys.argv[1:]))

    if args.report:
        REPORT_MODE = True
        for CATEGORY, step in STEPS:
            step()
        CATEGORY = "Folder redirection"
        provider = args.cloudstorage if "cloudstorage" in args else None
        if provider:
            configure_folder_redirection(provider)
        else:
            print("Folder redirection not checked - add --cloudstorage NAME to compare it too.")
        print_report()
        sys.exit(0)

    # Asked up front, before the sudo prompt and the slower steps, so the rest runs unattended.
    cloud_provider = args.cloudstorage if "cloudstorage" in args else prompt_for_provider()

    start_sudo_keepalive()
    for _, step in STEPS:
        step()
    configure_folder_redirection(cloud_provider)
    # Restarting Finder last also makes it pick up the redirected Desktop/Documents/Downloads.
    restart_apps(RESTART_APPS)

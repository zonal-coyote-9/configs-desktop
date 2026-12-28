#!/usr/bin/env python3
import argparse
import os
import shutil
import subprocess
import sys
import threading
import time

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


# None of these steps should abort the run if one fails (e.g. mas not signed
# in, or a single formula failing to build) - each is independent, so we
# just report and move on to the next one.


def run(cmd):
    result = subprocess.run(cmd)
    if result.returncode != 0:
        print(f"Warning: {' '.join(cmd)} exited with status {result.returncode}")


def update_homebrew():
    run(["brew", "update"])
    run(["brew", "upgrade"])
    run(["brew", "cleanup", "-s"])
    run(["brew", "upgrade", "--cask"])
    run(["brew", "doctor"])
    run(["brew", "missing"])


def update_mas_apps():
    if not shutil.which("mas"):
        print("mas not installed, skipping App Store updates")
        return
    run(["mas", "outdated"])
    run(["mas", "upgrade"])


def update_uv_tools():
    if not shutil.which("uv"):
        print("uv not installed, skipping uv tool updates")
        return
    run(["uv", "tool", "upgrade", "--all"])


def update_macos():
    run(["sudo", "softwareupdate", "--all", "--install", "--force", "-R"])


# ---------------------------------------------------------------------------
# Report - what's pending, without installing anything or asking for sudo
# ---------------------------------------------------------------------------

REPORT = []


def report_row(category, setting, expected, found):
    status = "OK" if str(expected) == str(found) else "MISMATCH"
    REPORT.append((category, setting, str(expected), str(found), status))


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
    print(f"\n{len(mismatches)} item(s) would change." if mismatches else "Everything is up to date.")


def output_lines(cmd, env=None):
    """Non-empty output lines of a read-only command, or None if it couldn't run."""
    try:
        result = subprocess.run(cmd, capture_output=True, text=True, env=env)
    except FileNotFoundError:
        return None
    if result.returncode != 0:
        return None
    return [line for line in result.stdout.splitlines() if line.strip()]


def report_updates():
    if not shutil.which("brew"):
        report_row("Homebrew", "Installed", "yes", "no")
    else:
        # Uses Homebrew's last-fetched package list - 'brew update' would change files, so it's
        # skipped here. Run 'brew update' first for an up-to-the-minute count.
        env = {**os.environ, "HOMEBREW_NO_AUTO_UPDATE": "1"}
        formulae = output_lines(["brew", "outdated", "--formula", "--quiet"], env)
        casks = output_lines(["brew", "outdated", "--cask", "--quiet"], env)
        report_row("Homebrew", "Outdated formulae", "0", len(formulae) if formulae is not None else "check failed")
        report_row("Homebrew", "Outdated casks", "0", len(casks) if casks is not None else "check failed")

    if shutil.which("mas"):
        apps = output_lines(["mas", "outdated"])
        report_row("App Store", "Outdated apps", "0", len(apps) if apps is not None else "check failed")
    else:
        report_row("App Store", "Outdated apps", "0", "mas not installed - not checked")

    if shutil.which("uv"):
        tools = output_lines(["uv", "tool", "list", "--outdated"])
        # Outdated tools are listed as "name v1.0 [latest: 1.1]". Ones installed from GitHub
        # aren't checked here, but the update itself does cover them.
        report_row("uv", "Outdated tools", "0",
                   sum("[latest:" in t for t in tools) if tools is not None else "check failed")

    print("Checking for macOS updates (this can take a minute)...")
    result = subprocess.run(["softwareupdate", "--list"], capture_output=True, text=True)
    labels = [line for line in (result.stdout + result.stderr).splitlines() if line.strip().startswith("* Label:")]
    report_row("macOS", "Pending software updates", "0", len(labels))
    for line in labels:
        print(f"  {line.strip()[2:]}")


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
    parser = argparse.ArgumentParser(description="Recurring maintenance: Homebrew formula/cask upgrades, "
                                                 "Mac App Store updates (mas), uv tools and macOS software updates. "
                                                 "Run with no options to show this help.")
    parser.add_argument("--run", action="store_true", help="Run the updates.")
    parser.add_argument("--report", action="store_true",
                        help="Show how many updates are pending, without installing anything.")
    args = parser.parse_args(normalize_switches(parser, sys.argv[1:]))
    if args.run and args.report:
        sys.exit("--run and --report can't be combined - pick one.")
    if args.report:
        report_updates()
        print_report()
        sys.exit(0)
    if not args.run:
        parser.print_help()
        sys.exit(0)

    # Cask upgrades that ship .pkg installers and softwareupdate both need sudo.
    start_sudo_keepalive()
    update_homebrew()
    update_mas_apps()
    update_uv_tools()
    update_macos()

#!/usr/bin/env python3
"""Moves day-to-day work to a standard (non-admin) account: creates a separate
local admin account, checks it really works, and only then removes your
everyday account from the admin group. Afterwards admin prompts and sudo
need the admin account's name and password. This is the macOS counterpart
to 06.Separate-Admin-Fedora.sh and 06.Separate-Admin-Windows.ps1.

Run it from your everyday account as your normal user, not with sudo -
commands that need elevation call 'sudo' themselves, and you're asked for
your password once at the start. Run with no options to show this help -
nothing changes until you pass --run (or --new-admin).

MODES
  --run
      Creates (or reuses) the admin account, then removes the everyday
      account from the admin group. Safety checks, in order - any failure
      stops BEFORE your account is demoted:
        1. you type YES to confirm the plan;
        2. the new account is created by sysadminctl, which asks for its
           password (and for yours, to grant it a Secure Token - see 5);
        3. it must exist and be in the admin group;
        4. you type its password again and it must authenticate
           (dscl -authonly) - this catches a mistyped password;
        5. if your account has a Secure Token (Apple Silicon and FileVault
           Macs), the new admin must have one too, or it couldn't install
           macOS updates or unlock the disk at startup.
      If the admin account already exists it's reused (checks 3-5 still
      apply). After demoting, it warns if a sudoers rule still gives the
      everyday account full sudo rights.

  --report
      Changes nothing and doesn't need admin rights, so it also works from
      the demoted account. Prints whether the everyday account is an
      admin, whether a separate admin account exists, and its Secure Token
      state.

  --restore-defaults
      Adds --demote-user back to the admin group. Run it while logged in
      as the admin account (sudo no longer works from the demoted one):
        ./06.Separate-Admin-Mac.py --restore-defaults --demote-user alice
      The admin account is left in place - deleting accounts isn't
      offered; remove it in System Settings > Users & Groups.

OPTIONS
  --new-admin NAME
      Short name of the admin account to create or reuse (implies --run
      when no mode is given). Without it you're asked.

  --demote-user NAME
      The everyday account to remove from (or, with --restore-defaults,
      add back to) the admin group. Default: the account running this.

EXAMPLES
  ./06.Separate-Admin-Mac.py --report
  ./06.Separate-Admin-Mac.py --new-admin localadmin
  ./06.Separate-Admin-Mac.py --restore-defaults --demote-user alice
"""

import argparse
import getpass
import os
import re
import subprocess
import sys
import threading
import time
from dataclasses import dataclass, field

# Ask for the sudo password once up front, then keep sudo's credential cache fresh in
# the background until the script exits. (Kept as a copy in each Mac script that needs
# it, so every script runs on its own.)
SUDO_REFRESH_SECONDS = 60

ADMIN_GROUP_SYSTEM_MEMBERS = {"root", "_mbsetupuser"}
SHORT_NAME_PATTERN = re.compile(r"^[a-z_][a-z0-9_-]{0,31}$")
CAT = "SeparateAdmin"

RESULTS = []
REPORT = []


@dataclass
class LogEntry:
    category: str
    action: str
    status: str


@dataclass
class ReportRow:
    category: str
    setting: str
    expected: str
    found: str
    status: str = field(init=False)

    def __post_init__(self):
        self.status = "OK" if str(self.expected) == str(self.found) else "MISMATCH"


def log(action, status):
    RESULTS.append(LogEntry(CAT, action, status))
    print(f"[{CAT}] {action} -> {status}")


def report_row(setting, expected, found):
    REPORT.append(ReportRow(CAT, setting, expected, found))


def sh(cmd):
    """Run a command for its output; never raises. Returns (returncode, stdout, stderr)."""
    try:
        result = subprocess.run(cmd, capture_output=True, text=True)
        return result.returncode, result.stdout.strip(), result.stderr.strip()
    except FileNotFoundError:
        return 127, "", f"{cmd[0]}: not found"


def run(cmd):
    """Run a state-changing command; warns but never raises on failure."""
    try:
        result = subprocess.run(cmd)
    except FileNotFoundError:
        print(f"Warning: {cmd[0]} not found, skipping")
        return
    if result.returncode != 0:
        print(f"Warning: {' '.join(cmd)} exited with status {result.returncode}")


def print_table(rows, headers):
    widths = [len(h) for h in headers]
    for row in rows:
        for i, cell in enumerate(row):
            widths[i] = max(widths[i], len(str(cell)))

    def fmt(cells):
        return "  ".join(str(c).ljust(w) for c, w in zip(cells, widths))

    print(fmt(headers))
    print(fmt(["-" * w for w in widths]))
    for row in rows:
        print(fmt(row))


def start_sudo_keepalive(demote_user):
    print("This needs administrator rights - enter your password once and the rest runs unattended.")
    if subprocess.run(["sudo", "-v"]).returncode != 0:
        sys.exit(f"sudo authentication failed - nothing was changed. If '{demote_user}' is already a "
                 "standard user, run this from the admin account instead.")

    def refresh():
        while True:
            time.sleep(SUDO_REFRESH_SECONDS)
            subprocess.run(["sudo", "-n", "-v"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    # Daemon thread: it dies with the script, so the cache just ages out normally afterwards.
    threading.Thread(target=refresh, daemon=True).start()


# ---------------------------------------------------------------------------
# Account checks
# ---------------------------------------------------------------------------

def _current_user():
    return os.environ.get("SUDO_USER") or getpass.getuser()


def _user_exists(user):
    return sh(["dscl", ".", "-read", f"/Users/{user}", "UniqueID"])[0] == 0


def _is_admin(user):
    rc, out, _ = sh(["dseditgroup", "-o", "checkmember", "-m", user, "admin"])
    return rc == 0 and out.startswith("yes")


def _admin_members():
    _, out, _ = sh(["dscl", ".", "-read", "/Groups/admin", "GroupMembership"])
    members = out.split(":", 1)[1].split() if ":" in out else []
    return [m for m in members if m not in ADMIN_GROUP_SYSTEM_MEMBERS]


def _has_secure_token(user):
    _, out, err = sh(["sysadminctl", "-secureTokenStatus", user])
    return "ENABLED" in out + err  # sysadminctl reports this on stderr


def _sudo_grants_all(user):
    """True if sudoers still gives this user full rights by some other rule."""
    # A just-demoted account can only list its own rules (no -U); sudo -n fails if none apply.
    cmd = ["sudo", "-n", "-l"] + ([] if user == getpass.getuser() else ["-U", user])
    _, out, _ = sh(cmd)
    return re.search(r"\(ALL( : ALL)?\) ALL", out) is not None


# ---------------------------------------------------------------------------
# Modes
# ---------------------------------------------------------------------------

def report(new_admin, demote_user):
    report_row(f"'{demote_user}' is an administrator", "no", "yes" if _is_admin(demote_user) else "no")
    if new_admin:
        admins = [new_admin]
        ok = _user_exists(new_admin) and _is_admin(new_admin)
        report_row(f"Separate admin account '{new_admin}'", "yes", "yes" if ok else "no")
    else:
        admins = [m for m in _admin_members() if m != demote_user]
        report_row(f"Separate admin account exists ({', '.join(admins) or 'none'})",
                   "yes", "yes" if admins else "no")
    # Only meaningful where Secure Tokens are in use (Apple Silicon / FileVault).
    if _has_secure_token(demote_user):
        for admin in admins:
            if _user_exists(admin):
                report_row(f"'{admin}' has a Secure Token", "yes", "yes" if _has_secure_token(admin) else "no")


def restore(demote_user):
    if _is_admin(demote_user):
        log(f"'{demote_user}' admin rights", "Already an administrator - nothing to do")
    else:
        run(["sudo", "dseditgroup", "-o", "edit", "-a", demote_user, "-t", "user", "admin"])
        log(f"'{demote_user}' admin rights",
            "Restored" if _is_admin(demote_user) else "FAILED - check 'dseditgroup -o checkmember'")
    log("Admin account", "Left in place - deleting accounts isn't offered; remove it in "
                         "System Settings > Users & Groups if you no longer need it")


def separate(new_admin, demote_user):
    if not new_admin:
        new_admin = input("Short name for the new admin account (e.g. localadmin): ").strip()
    if not SHORT_NAME_PATTERN.match(new_admin or ""):
        log("Separate", f"Skipped - '{new_admin}' isn't a valid short name (lowercase letters, "
                        "digits, _ or -, starting with a letter)")
        return
    if new_admin == demote_user:
        log("Separate", "Skipped - the new admin account can't be the account being demoted")
        return

    need_token = _has_secure_token(demote_user)
    exists = _user_exists(new_admin)
    print(f"\nThis will {'reuse' if exists else 'create'} the admin account '{new_admin}', then remove "
          f"'{demote_user}' from the admin group.")
    print(f"Afterwards '{demote_user}' can't use sudo or approve admin prompts - you'll enter "
          f"'{new_admin}' and its password instead.")
    if input("Type YES to continue: ").strip() != "YES":
        log("Separate", "Cancelled - nothing changed")
        return

    if exists:
        if not _is_admin(new_admin):
            log("Separate", f"Stopped - '{new_admin}' already exists but isn't an admin; pick another name")
            return
        log(f"Admin account '{new_admin}'", "Already exists - reusing it")
    else:
        cmd = ["sudo", "sysadminctl", "-addUser", new_admin, "-fullName", "Administrator",
               "-password", "-", "-admin"]
        if need_token:
            # Granting a Secure Token needs an existing token holder's credentials.
            cmd += ["-adminUser", demote_user, "-adminPassword", "-"]
            print(f"sysadminctl will ask for the NEW account's password, and for the password of "
                  f"'{demote_user}' (to give the new account a Secure Token). Read each prompt carefully.")
        else:
            print("sysadminctl will ask for the NEW account's password.")
        run(cmd)
        if not (_user_exists(new_admin) and _is_admin(new_admin)):
            log("Separate", f"Stopped - '{new_admin}' wasn't created as an admin; '{demote_user}' left unchanged")
            return
        log(f"Admin account '{new_admin}'", "Created")

    print(f"Confirm the password for '{new_admin}' - type it again:")
    if subprocess.run(["dscl", ".", "-authonly", new_admin]).returncode != 0:
        log("Separate", f"Stopped - the password for '{new_admin}' didn't authenticate; '{demote_user}' left "
                        f"unchanged. Reset it with: sudo sysadminctl -resetPasswordFor {new_admin} -newPassword -")
        return

    if need_token and not _has_secure_token(new_admin):
        log("Separate", f"Stopped - '{new_admin}' has no Secure Token, so it couldn't install macOS "
                        f"updates or unlock FileVault; '{demote_user}' left unchanged. Grant one with: "
                        f"sudo sysadminctl -secureTokenOn {new_admin} -password - "
                        f"-adminUser {demote_user} -adminPassword -")
        return

    if not _is_admin(demote_user):
        log(f"'{demote_user}' admin rights", "Already a standard user")
        return
    run(["sudo", "dseditgroup", "-o", "edit", "-d", demote_user, "-t", "user", "admin"])
    if _is_admin(demote_user):
        log(f"'{demote_user}' admin rights", "FAILED - still an administrator")
        return
    log(f"'{demote_user}' admin rights",
        f"Removed - now a standard user; use '{new_admin}' when macOS asks for an administrator")
    if _sudo_grants_all(demote_user):
        log("sudoers", f"WARNING - a sudoers rule still gives '{demote_user}' full sudo rights; "
                       "check /etc/sudoers and /etc/sudoers.d")


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------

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


def build_parser():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--run", action="store_true",
                        help="Create the admin account and demote the everyday account.")
    parser.add_argument("--report", action="store_true", help="Show the current state; change nothing.")
    parser.add_argument("--restore-defaults", action="store_true", dest="restore_defaults",
                        help="Add --demote-user back to the admin group (run from the admin account).")
    parser.add_argument("--new-admin", metavar="NAME", dest="new_admin",
                        help="Short name of the admin account to create or reuse.")
    parser.add_argument("--demote-user", metavar="NAME", dest="demote_user",
                        help="Account to demote or restore (default: the account running this).")
    return parser


def main():
    parser = build_parser()
    if len(sys.argv) == 1:
        parser.print_help()
        return
    args = parser.parse_args(normalize_switches(parser, sys.argv[1:]))

    if sum([args.run, args.report, args.restore_defaults]) > 1:
        print("--run, --report and --restore-defaults can't be combined - pick one.", file=sys.stderr)
        sys.exit(1)
    if not (args.run or args.report or args.restore_defaults or args.new_admin):
        print("Nothing to do - pass --run, --report or --restore-defaults. Run with --help for details.")
        return

    if args.restore_defaults and not args.demote_user:
        sys.exit("--restore-defaults needs --demote-user NAME (the everyday account to make an admin again).")
    demote_user = args.demote_user or _current_user()
    if demote_user == "root":
        sys.exit("Run this from your everyday account (not as root), or pass --demote-user NAME.")
    if not _user_exists(demote_user):
        sys.exit(f"No account named '{demote_user}' on this Mac - check --demote-user.")

    if args.report:
        report(args.new_admin, demote_user)
        print()
        print_table([[r.category, r.setting, r.expected, r.found, r.status] for r in REPORT],
                    ["Category", "Setting", "Expected", "Found", "Status"])
        mismatches = [r for r in REPORT if r.status == "MISMATCH"]
        print()
        if mismatches:
            for r in mismatches:
                print(f" - {r.setting}: expected '{r.expected}', found '{r.found}'")
            print(f"\n{len(mismatches)} setting(s) do not match.")
        else:
            print("The everyday account is a standard user and a separate admin account exists.")
        return

    start_sudo_keepalive(demote_user)
    if args.restore_defaults:
        restore(demote_user)
    else:
        separate(args.new_admin, demote_user)

    if RESULTS:
        print()
        print_table([[r.category, r.action, r.status] for r in RESULTS], ["Category", "Action", "Status"])


if __name__ == "__main__":
    main()

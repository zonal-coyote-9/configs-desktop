# DesktopConfig
Scripts and tools related to new system configuration.

## Overview

This repo holds first-run setup, configuration, security-hardening, and maintenance scripts for three desktop platforms — [Fedora](#fedora), [Mac](#mac), and [Windows](#windows) — plus cross-platform utilities in [Functions/](#functions).

Every platform follows the same general shape:

1. **Setup** — one-time, run right after a fresh OS install. Installs apps and baseline settings.
2. **Configure** — one-time, applies OS preference tweaks.
3. **Secure** — optional, run any time after setup. Reversible hardening in independently-selectable categories, with harden / report / restore-defaults modes.
4. **Update** — recurring, run any time to pull in OS/package updates. Not a first-run step.
5. **Separate admin** — optional, one-time, run last. Creates a separate admin account and makes your everyday account a standard user.
6. **Cyber tools** — optional, run any time after setup but before separate admin. Installs incident response, OSINT (open-source intelligence) and security testing tools picked from menus, plus a Desktop folder of useful websites.

Each folder has its own README with full usage for every script: [Fedora](Fedora/README.md), [Mac](Mac/README.md), [Windows](Windows/README.md), [Functions](Functions/README.md). The platform READMEs are also included in each platform's release download.

Every Fedora, Mac and Windows script shows its help when run with no options and only makes changes once you pass `-Run` (or the script's own options). Every script that makes changes also has `-Report`, which compares the machine as it is with what the script would do, without changing anything. The Fedora and Mac scripts also accept the two-dash style, such as `--run` and `--install-all`; Windows doesn't.

All setup/secure/update scripts are written to be idempotent — safe to re-run if interrupted or to pick up where a previous run left off (e.g. after a required reboot).

## Run directly from GitHub

You don't need to clone this repo: nearly every script can be run with one pasted line. Each README has the exact lines for every script:

| Platform | What you paste | Every script |
|---|---|---|
| Mac | `python3 <(curl -fsSL URL) -Report` | [Mac one-liners](Mac/README.md#run-directly-from-github) |
| Fedora | `bash <(curl -fsSL URL) -Report` | [Fedora one-liners](Fedora/README.md#run-directly-from-github) |
| Windows | `irm URL -OutFile ($f = "$env:TEMP\script.ps1"); if ($?) { & $f -Report }` | [Windows one-liners](Windows/README.md#run-directly-from-github) |
| Functions | `uvx --from "git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions" genpass` | [Functions one-liners](Functions/README.md#run-directly-from-github) |

`URL` is the script's address on GitHub, e.g. `https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/04.Update-Mac.py`. For example, to see which updates a Mac is missing:

```bash
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/04.Update-Mac.py) -Report
```

These always run the latest version from the `main` branch. Read a script before running it, and start with `-Report`, which changes nothing.

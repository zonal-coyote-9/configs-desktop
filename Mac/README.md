# Mac

Scripts for setting up, configuring, updating and hardening a Mac. They're numbered in the order you'd run them on a new machine:

| Step | Script | When to run it |
|---|---|---|
| 1 | [01.Setup-Mac.py](01.Setup-Mac.py) | Once, right after a fresh macOS install |
| 2 | [02.Configure-Mac.py](02.Configure-Mac.py) | Once, after setup |
| 4 | [04.Update-Mac.py](04.Update-Mac.py) | Any time, for recurring updates |
| 5 | [05.Secure-Mac.py](05.Secure-Mac.py) | Any time after setup (optional) |
| 6 | [06.Separate-Admin-Mac.py](06.Separate-Admin-Mac.py) | Once, last (optional) |
| – | [MacSystemInfo.py](MacSystemInfo.py) | Any time, to see hardware/software details |

## Requirements

- Python 3, which macOS provides once the Xcode Command Line Tools are installed (`01.Setup-Mac.py` installs them).
- Run each script from Terminal as your **normal user**, not with `sudo`. Scripts that need administrator rights ask for your password **once** at the start, then run unattended.
- Every script is self-contained, so any one can be copied and run on its own.
- All scripts are safe to re-run: steps that are already done are skipped or re-applied with the same result.

Run a script with `./01.Setup-Mac.py` (they're executable) or `python3 01.Setup-Mac.py`. Running a script with no options shows its help — nothing changes until you pass `--run` (or the script's own options).

Every script that changes something also has **`--report`**: it compares this Mac with what the script would do and prints a table of each item's expected and current value, with the differences listed at the end. It changes nothing, doesn't ask for your password and doesn't prompt.

---

## 01.Setup-Mac.py — first-run setup

Gets a freshly installed Mac ready:

1. Sets the computer name (see `--machine-name` below).
2. Asks which apps you want from a menu per category: Comms, Media, Office Apps, Utilities, Cloud Storage, Dev, Creative, Others, AI, Incident Response, and a Mac-only **CLI Tools** menu (modern replacements like `eza` and `bat` used by the shell aliases). All menus are answered up front, so the long installs run unattended.
3. Installs the Xcode Command Line Tools (a system dialog appears; click through it).
4. Installs Homebrew and adds it to your shell's `PATH`.
5. Installs the apps you picked with Homebrew, or the Mac App Store for App Store apps. `mas` (the App Store command-line tool) is installed automatically if you picked any App Store apps. Any failures are listed at the end.

```bash
./01.Setup-Mac.py --run                                      # asks for everything
./01.Setup-Mac.py --install-all                              # no app menus - install every app
./01.Setup-Mac.py --machine-name "Tim's MacBook Pro" --install-all   # no prompts except your password
./01.Setup-Mac.py --report                                   # what's missing - changes nothing
```

| Option | What it does |
|---|---|
| `--run` | Runs setup, asking for anything not given on the command line. Not needed when `--machine-name` or `--install-all` is given. |
| `--machine-name NAME` | Sets the computer name, even if the Mac was renamed before. Without it, you're only asked while the Mac still has its factory name (e.g. "Tim's MacBook Pro"). The friendly name is used as typed; the network host name gets a cleaned-up version (`tims-macbook-pro`). |
| `--install-all` | Skips the app menus and installs every app in every category. |
| `--report` | Checks the computer name, the Xcode Command Line Tools, Homebrew and **every app in the catalog** (there are no menus in a report, so apps you'd skip show up as missing too). Add `--machine-name` to check a specific name. |

**Menu keys:** `A` = all apps in the category, `S` or Enter = skip it, `Q` = quit without installing anything, or numbers such as `1,3`.

**Incident Response menu:** tools for collecting and analysing evidence, the same as on Fedora and Windows where possible.

- **From Homebrew:** osquery, YARA, Cutter, ClamAV, ExifTool, Nmap, The Sleuth Kit, KnockKnock (shows what starts automatically), Zeek and Microsoft's Mac versions of the Sysinternals tools (ProcDump, Process Explorer, ZoomIt, jcd and listent).
- **From PyPI, using `uv`:** Volatility 3 (`vol`) and oletools (`olevba` and others).
- **Downloaded to `~/.local`:** Velociraptor, capa and Eric Zimmerman's command-line tools (e.g. `EvtxECmd`, `MFTECmd`). His graphical tools only run on Windows. `~/.local/bin` is added to your `PATH`, so open a new terminal to use them.
- **NetworkMiner** doesn't run natively on current macOS, so Zeek takes its place.
- **ClamAV** needs virus definitions before its first scan: copy `$(brew --prefix)/etc/clamav/freshclam.conf.sample` to `freshclam.conf` in the same folder, delete its `Example` line, then run `freshclam`.
- `04.Update-Mac.py` updates the Homebrew and `uv` tools. To update the downloaded ones, pick them again in this script.

**Functions tools**, in the Utilities menu, are this repo's own commands such as `genpass` and `group-downloads` — see [Functions](../Functions/README.md). They're installed from GitHub with `uv`.

> Cricut Design Space isn't available through Homebrew — install it from cricut.com/setup.

---

## 02.Configure-Mac.py — preference settings

Applies a set of macOS preferences, then restarts the affected apps (Finder, Dock, etc.) so they take effect:

- **Dock:** 48px icons, no recent apps, running-app indicators.
- **Finder:** status and path bars, all file extensions shown, list view everywhere, folders sorted first, search the current folder, no warnings when changing extensions or emptying the Trash, no `.DS_Store` files on network/USB drives. It also **resets saved per-folder view settings** (deletes `.DS_Store` files under your home folder, except on the Desktop) so list view applies everywhere.
- **Look and feel:** less-rounded window corners, traditional sidebar, menu bar clock with date, system-wide 24-hour time.
- **Apps:** TextEdit opens plain-text documents; Mail and Music tweaks; Safari searches with DuckDuckGo and shows its developer tools; Photos doesn't open when a device is plugged in; save dialogs and print panels open expanded; new documents save to disk instead of iCloud.
- **Input:** tap to click, bottom-right-corner right-click, full keyboard access.
- **System:** startup chime muted, Application Firewall and stealth mode on, automatic software updates on, a login-window message, and system info shown when you click the login-window clock.
- **Terminal:** installs the files from [Terminal/](Terminal/) (see below) and the "PowerShell" Terminal profile, and creates a "One Half Dark" Terminal profile (SF Mono 12) that new windows use by default. The same colour scheme and prompt are set up on Windows and Fedora.
- **Folder redirection (optional):** moves Desktop, Documents and Downloads into a cloud storage folder and leaves shortcuts behind, so they sync.

```bash
./02.Configure-Mac.py --run                        # asks whether to redirect folders (Enter = no)
./02.Configure-Mac.py --cloudstorage 'Proton Drive'   # redirect into Proton Drive without asking
./02.Configure-Mac.py --cloudstorage None          # skip redirection without asking
./02.Configure-Mac.py --report                      # which settings would change - changes nothing
```

| Option | What it does |
|---|---|
| `--run` | Applies the settings, asking about folder redirection. Not needed when `--cloudstorage` is given. |
| `--cloudstorage NAME` | `'Proton Drive'`, `'iCloud Drive'`, or `'None'`. Case and spacing don't matter (`proton`, `icloud` work). Also accepted as `--cloud-storage`. |
| `--report` | Compares every setting, file and Terminal profile with what the script would set. Folder redirection is only compared when you also give `--cloudstorage NAME`. Also counts the `.DS_Store` files the run would delete. |

**About folder redirection:**
- The provider's app must already be installed, signed in and synced. If its folder isn't found, redirection is skipped with a message rather than moving files into a folder that doesn't sync.
- Downloads goes inside Documents in the cloud — the same layout as on Windows.
- Each folder is replaced by a **symbolic link** to its cloud copy (macOS has no supported way to move these folders, except iCloud's own Desktop & Documents option). Finder and apps follow the link; some show the cloud path rather than "Desktop" or "Documents".
- macOS protects `~/Desktop` and `~/Documents` against deletion. Once a folder has been emptied into the cloud, the script lifts that protection so the folder can be replaced by the link, and puts it back if anything goes wrong.
- Your terminal app needs access to Desktop and Documents (System Settings › Privacy & Security › Files and Folders, or Full Disk Access). Without it, those folders are skipped with a message before anything moves.
- A file that already exists in the cloud folder is never overwritten. If anything can't be moved, that folder is left where it is with those files still inside.

> **Heads-up:**
> - This **replaces** your `~/.zshrc` and PowerShell profile with the repo's versions — copy anything you want to keep first.
> - The TextEdit, Mail and Safari developer-tools settings need your terminal app to have **Full Disk Access** (System Settings › Privacy & Security). The script tells you if they couldn't be applied.

---

## 04.Update-Mac.py — recurring updates

Updates everything in one go:

1. Homebrew: `brew update`, upgrades all formulae and casks, cleans up old versions, and runs `brew doctor`.
2. Mac App Store apps (if `mas` is installed).
3. Command-line tools installed with `uv`.
4. macOS itself with `softwareupdate --all --install`.

```bash
./04.Update-Mac.py --run
./04.Update-Mac.py --report    # how many updates are pending - installs nothing
```

`--report` uses Homebrew's last-downloaded package list (refreshing it would change files), so run `brew update` first if you want an up-to-the-minute count.

`uv` keeps its tools per account, so if you use a separate admin account, run `uv tool upgrade --all` from your everyday account instead.

> **The Mac restarts automatically** if a macOS update needs it — save your work first.

---

## 05.Secure-Mac.py — security hardening (optional)

Applies reversible security settings in independent categories. Each category has three modes:

- **Harden** (default): applies the settings.
- **`--report`**: changes nothing; prints a table of each setting's expected and actual value, with mismatches listed at the end.
- **`--restore-defaults`**: puts the selected categories back to macOS's out-of-box settings.

```bash
./05.Secure-Mac.py --all --report        # see what would change - start here
./05.Secure-Mac.py --all                 # apply every standard category
./05.Secure-Mac.py --firewall --filevault --gatekeeper
./05.Secure-Mac.py --ssh --lockscreen --restore-defaults
```

| Category | What hardening does |
|---|---|
| `--firewall` | Application Firewall, stealth mode and detailed connection logging on. |
| `--filevault` | Turns on disk encryption. **Save the recovery key it prints.** Restore decrypts the disk (slow; warns first). |
| `--gatekeeper` | Makes sure Gatekeeper and download quarantine (the "downloaded from the internet" check) are on. |
| `--sip` | Reports whether System Integrity Protection is on. It can only be changed from Recovery Mode, so this never changes it. |
| `--ssh` | Turns Remote Login (SSH) off. With `--keep-ssh`, keeps it on but hardened: no root login, key-only sign-in if you have keys set up (add `--keep-password-auth` to keep passwords). |
| `--sharing` | Turns off File Sharing, Screen Sharing, Printer Sharing and Remote Apple Events. |
| `--sudo` | Per-terminal sudo sessions, commands run with sudo no longer read your own config files (`HOME` isn't passed through), and every sudo command logged to `/var/log/sudo.log`. |
| `--lockscreen` | Password required immediately after sleep or screen saver, 10-minute idle lock, automatic login off. The login window asks for your name and password instead of listing accounts, and never shows the password hint. |
| `--audit` | Checks the built-in audit system is running (report only; doesn't edit its settings). |
| `--credential-hardening` | Guest account off; passwords must be 14+ characters with 3 of 4 character types; 15-minute lockout after 10 wrong attempts. Existing passwords keep working until next changed. |
| `--privacy` | Stops sharing Mac Analytics with Apple and app developers, silences the crash dialog, turns off personalized ads. |
| `--software-update` | Turns on automatic checking, downloading and installing of updates (doesn't install anything now — use `04.Update-Mac.py`). |
| `--homebrew` | Turns Homebrew analytics off and refuses downloads that redirect from HTTPS to HTTP, for every account (via `/etc/homebrew/brew.env`). Skipped if Homebrew isn't installed. |
| `--terminal` | Turns on Secure Keyboard Entry in Terminal, so other apps can't read what you type there. Quit and reopen Terminal to apply. |
| `--edge` | Microsoft Edge security/privacy policies, including hiding your local IP address from WebRTC (skipped if Edge isn't installed). Fully quit and reopen Edge, then check `edge://policy`. |

**Opt-in categories** — not included in `--all`; you must name them:

| Category | What it does |
|---|---|
| `--firewall-strict` | The firewall stops automatically allowing signed apps, so macOS asks before any app accepts incoming connections. AirDrop keeps working. Needs `--firewall` on. |
| `--edge-strict` | Stricter Edge policies, including HTTPS-only mode, which **breaks plain-HTTP sites** (e.g. home lab pages). SmartScreen warnings can't be clicked through, and Basic sign-in is off, so **homelab devices with a Basic sign-in page stop working**. |
| `--bonjour` | Stops this Mac advertising itself on the local network. **Other devices can no longer find it as an AirPlay receiver or see printers/folders it shares.** Restart to apply. |
| `--umask` | New files and folders are readable only by you (`077` instead of `022`). **Other accounts, including an admin account from `06.Separate-Admin-Mac.py`, can't read files you create.** Restart to apply. |
| `--encrypted-dns` | Saves and opens a profile that sends DNS lookups encrypted to Quad9 (`nativehome.net` names still use your network's own DNS server). **You finish the install yourself** in System Settings > General > Device Management (macOS doesn't let scripts install profiles). |

> Some categories that exist on Windows/Fedora are deliberately absent: macOS protects camera/mic blocking and Bonjour/mDNS itself behind System Integrity Protection, so they can't be safely scripted. (`--bonjour` only stops this Mac advertising itself, which is an ordinary setting.)

---

## 06.Separate-Admin-Mac.py — separate admin account (optional)

Moves your everyday account to a standard (non-admin) account, with a separate account for admin tasks. Run it **last**, after the other scripts, from your everyday account:

```bash
./06.Separate-Admin-Mac.py --report                    # see where you stand - changes nothing
./06.Separate-Admin-Mac.py --new-admin localadmin      # create localadmin, then demote you
```

1. Shows the plan and asks you to type `YES`.
2. Creates the admin account (or reuses it if it exists). You're asked for its password, and for your own so it gets a **Secure Token** — without one it couldn't install macOS updates or unlock FileVault.
3. You type the new account's password again to prove it works.
4. Only then removes your account from the admin group. Any failed check stops before this point, leaving your account unchanged.

| Option | What it does |
|---|---|
| `--run` | Does the steps above, asking for the admin account's name. Not needed when `--new-admin` is given. |
| `--new-admin NAME` | Short name of the admin account to create or reuse. |
| `--demote-user NAME` | The account to demote. Default: you. |
| `--report` | Shows whether you're an admin and whether a separate admin account exists. Doesn't need admin rights, so it works after you're demoted. |
| `--restore-defaults` | Makes `--demote-user` an admin again. Run it from the admin account (`su localadmin` in Terminal): `./06.Separate-Admin-Mac.py --restore-defaults --demote-user YOURNAME`. |

The admin account is never deleted automatically — remove it in System Settings › Users & Groups if you no longer need it.

**Afterwards:**
- macOS asks for the admin account's name and password whenever something needs admin rights.
- `sudo` no longer works from your account — macOS's `sudo` only takes your own password. For admin work in Terminal, run `su localadmin` first, then `sudo`.
- `04.Update-Mac.py` and `05.Secure-Mac.py` need `sudo`, so run them from a `su localadmin` shell. Homebrew still belongs to your account, though, so run `brew` commands from your own account. Install macOS updates from System Settings › General › Software Update.
- Homebrew casks that use a `.pkg` installer need `sudo`, so they fail from your account.

---

## MacSystemInfo.py — system information

Prints hardware, software, storage, power and display details using `system_profiler`.

```bash
./MacSystemInfo.py --run
```

---

## Terminal/

Shell configuration installed by `02.Configure-Mac.py` — not run directly:

| File | What it is |
|---|---|
| `.zshrc` | Prompt in the form `user@host\|HH:MM:SS\|MM/DD/YY /full/path %` (the same on all three platforms), coloured `ls` output, and loads every alias file below. |
| `.bash_aliases/` | Aliases grouped by topic: `base`, `cleanup`, `diagnostics`, `docker`, `git`, `safety` (`rm` asks before deleting, `cp`/`mv` before overwriting), and `unix` (modern tools like `eza`/`bat`, only used if installed). |
| `Microsoft.PowerShell_profile.ps1` | The same prompt for PowerShell, folder and file colours to match `ls`, and an `ls` that accepts Unix flags such as `ls -al`. Its look-and-feel section is shared with the Windows profile. |
| `PowerShell.terminal` | A Terminal.app profile named "PowerShell". |

---

## Run directly from GitHub

These commands run the latest version from the `main` branch. Run only the command for the script you want. Review a script before running it; these scripts can change system settings and install software.

```bash
python3 -c 'import urllib.request; u="https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/01.Setup-Mac.py"; exec(compile(urllib.request.urlopen(u).read(), u, "exec"))' --run
```

`02.Configure-Mac.py` also installs files from the repository's `Terminal/` folder, so clone the repository to keep those companion files available:

```bash
repo="$(mktemp -d)" && git clone --depth 1 https://github.com/zonal-coyote-9/configs-desktop.git "$repo" && python3 "$repo/Mac/02.Configure-Mac.py" --run
```

```bash
python3 -c 'import urllib.request; u="https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/04.Update-Mac.py"; exec(compile(urllib.request.urlopen(u).read(), u, "exec"))' --run
python3 -c 'import urllib.request; u="https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/05.Secure-Mac.py"; exec(compile(urllib.request.urlopen(u).read(), u, "exec"))' --all --report
python3 -c 'import urllib.request; u="https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/06.Separate-Admin-Mac.py"; exec(compile(urllib.request.urlopen(u).read(), u, "exec"))' --report
python3 -c 'import urllib.request; u="https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/MacSystemInfo.py"; exec(compile(urllib.request.urlopen(u).read(), u, "exec"))' --run
```

# Mac

Scripts for setting up, configuring, updating and hardening a Mac. They're numbered in the order you'd run them on a new machine:

| Step | Script | When to run it |
|---|---|---|
| 1 | [01.Setup-Mac.py](01.Setup-Mac.py) | Once, right after a fresh macOS install |
| 2 | [02.Configure-Mac.py](02.Configure-Mac.py) | Once, after setup |
| 4 | [04.Update-Mac.py](04.Update-Mac.py) | Any time, for recurring updates |
| 5 | [05.Secure-Mac.py](05.Secure-Mac.py) | Any time after setup (optional) |
| 6 | [06.Separate-Admin-Mac.py](06.Separate-Admin-Mac.py) | Once, last (optional) |
| 7 | [07.Setup-CyberTools-Mac.py](07.Setup-CyberTools-Mac.py) | Any time after setup, before 06 (optional) |
| – | [MacSystemInfo.py](MacSystemInfo.py) | Any time, to see hardware/software details |

## Requirements

- Python 3, which macOS provides once the Xcode Command Line Tools are installed (`01.Setup-Mac.py` installs them).
- Run each script from Terminal as your **normal user**, not with `sudo`. Scripts that need administrator rights ask for your password **once** at the start, then run unattended.
- Every script is self-contained, so any one can be copied and run on its own.
- All scripts are safe to re-run: steps that are already done are skipped or re-applied with the same result.

Run a script with `./01.Setup-Mac.py` (they're executable) or `python3 01.Setup-Mac.py`. Running a script with no options shows its help — nothing changes until you pass `-Run` (or the script's own options). Options work with one dash or two and in any capitalization, so `-InstallAll` and `--install-all` are the same.

Every script that changes something also has **`-Report`**: it compares this Mac with what the script would do and prints a table of each item's expected and current value, with the differences listed at the end. It changes nothing, doesn't ask for your password and doesn't prompt.

---

## 01.Setup-Mac.py — first-run setup

Gets a freshly installed Mac ready:

1. Sets the computer name (see `-MachineName` below).
2. Asks which apps you want from a menu per category: Comms, Media, Office Apps, Utilities, Cloud Storage, Dev, Creative, Others, AI, and a Mac-only **CLI Tools** menu (modern replacements like `eza` and `bat` used by the shell aliases). All menus are answered up front, so the long installs run unattended.
3. Installs the Xcode Command Line Tools (a system dialog appears; click through it).
4. Installs Homebrew and adds it to your shell's `PATH`.
5. Installs the apps you picked with Homebrew, or the Mac App Store for App Store apps. `mas` (the App Store command-line tool) is installed automatically if you picked any App Store apps. Any failures are listed at the end.

```bash
./01.Setup-Mac.py -Run                                       # asks for everything
./01.Setup-Mac.py -InstallAll                                # no app menus - install every app
./01.Setup-Mac.py -MachineName "Tim's MacBook Pro" -InstallAll       # no prompts except your password
./01.Setup-Mac.py -Report                                    # what's missing - changes nothing
```

| Option | What it does |
|---|---|
| `-Run` | Runs setup, asking for anything not given on the command line. Not needed when `-MachineName` or `-InstallAll` is given. |
| `-MachineName NAME` | Sets the computer name, even if the Mac was renamed before. Without it, you're only asked while the Mac still has its factory name (e.g. "Tim's MacBook Pro"). The friendly name is used as typed; the network host name gets a cleaned-up version (`tims-macbook-pro`). |
| `-InstallAll` | Skips the app menus and installs every app in every category. |
| `-Report` | Checks the computer name, the Xcode Command Line Tools, Homebrew and **every app in the catalog** (there are no menus in a report, so apps you'd skip show up as missing too). Add `-MachineName` to check a specific name. |

**Menu keys:** `A` = all apps in the category, `S` or Enter = skip it, `Q` = quit without installing anything, or numbers such as `1,3`.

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
./02.Configure-Mac.py -Run                         # asks whether to redirect folders (Enter = no)
./02.Configure-Mac.py -CloudStorage 'Proton Drive'    # redirect into Proton Drive without asking
./02.Configure-Mac.py -CloudStorage None           # skip redirection without asking
./02.Configure-Mac.py -Report                       # which settings would change - changes nothing
```

| Option | What it does |
|---|---|
| `-Run` | Applies the settings, asking about folder redirection. Not needed when `-CloudStorage` is given. |
| `-CloudStorage NAME` | `'Proton Drive'`, `'iCloud Drive'`, or `'None'`. Case and spacing don't matter (`proton`, `icloud` work). |
| `-Report` | Compares every setting, file and Terminal profile with what the script would set. Folder redirection is only compared when you also give `-CloudStorage NAME`. Also counts the `.DS_Store` files the run would delete. |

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
./04.Update-Mac.py -Run
./04.Update-Mac.py -Report     # how many updates are pending - installs nothing
```

`-Report` uses Homebrew's last-downloaded package list (refreshing it would change files), so run `brew update` first if you want an up-to-the-minute count.

`uv` keeps its tools per account, so if you use a separate admin account, run `uv tool upgrade --all` from your everyday account instead.

> **The Mac restarts automatically** if a macOS update needs it — save your work first.

---

## 05.Secure-Mac.py — security hardening (optional)

Applies reversible security settings in independent categories. Each category has three modes:

- **Harden** (default): applies the settings.
- **`-Report`**: changes nothing; prints a table of each setting's expected and actual value, with mismatches listed at the end.
- **`-RestoreDefaults`**: puts the selected categories back to macOS's out-of-box settings.

```bash
./05.Secure-Mac.py -All -Report          # see what would change - start here
./05.Secure-Mac.py -All                  # apply every standard category
./05.Secure-Mac.py -Firewall -FileVault -Gatekeeper
./05.Secure-Mac.py -Ssh -Lockscreen -RestoreDefaults
```

| Category | What hardening does |
|---|---|
| `-Firewall` | Application Firewall, stealth mode and detailed connection logging on. |
| `-FileVault` | Turns on disk encryption. **Save the recovery key it prints.** Restore decrypts the disk (slow; warns first). |
| `-Gatekeeper` | Makes sure Gatekeeper and download quarantine (the "downloaded from the internet" check) are on. |
| `-Sip` | Reports whether System Integrity Protection is on. It can only be changed from Recovery Mode, so this never changes it. |
| `-Ssh` | Turns Remote Login (SSH) off. With `-KeepSsh`, keeps it on but hardened: no root login, key-only sign-in if you have keys set up (add `-KeepPasswordAuth` to keep passwords). |
| `-Sharing` | Turns off File Sharing, Screen Sharing, Printer Sharing and Remote Apple Events. |
| `-Sudo` | Per-terminal sudo sessions, commands run with sudo no longer read your own config files (`HOME` isn't passed through), and every sudo command logged to `/var/log/sudo.log`. |
| `-Lockscreen` | Password required immediately after sleep or screen saver, 10-minute idle lock, automatic login off. The login window asks for your name and password instead of listing accounts, and never shows the password hint. |
| `-Audit` | Checks the built-in audit system is running (report only; doesn't edit its settings). |
| `-CredentialHardening` | Guest account off; passwords must be 14+ characters with 3 of 4 character types; 15-minute lockout after 10 wrong attempts. Existing passwords keep working until next changed. |
| `-Privacy` | Stops sharing Mac Analytics with Apple and app developers, silences the crash dialog, turns off personalized ads. |
| `-SoftwareUpdate` | Turns on automatic checking, downloading and installing of updates (doesn't install anything now — use `04.Update-Mac.py`). |
| `-Homebrew` | Turns Homebrew analytics off and refuses downloads that redirect from HTTPS to HTTP, for every account (via `/etc/homebrew/brew.env`). Skipped if Homebrew isn't installed. |
| `-Terminal` | Turns on Secure Keyboard Entry in Terminal, so other apps can't read what you type there. Quit and reopen Terminal to apply. |
| `-Edge` | Microsoft Edge security/privacy policies, including hiding your local IP address from WebRTC (skipped if Edge isn't installed). Fully quit and reopen Edge, then check `edge://policy`. |

**Opt-in categories** — not included in `-All`; you must name them:

| Category | What it does |
|---|---|
| `-FirewallStrict` | The firewall stops automatically allowing signed apps, so macOS asks before any app accepts incoming connections. AirDrop keeps working. Needs `-Firewall` on. |
| `-EdgeStrict` | Stricter Edge policies, including HTTPS-only mode, which **breaks plain-HTTP sites** (e.g. home lab pages). SmartScreen warnings can't be clicked through, and Basic sign-in is off, so **homelab devices with a Basic sign-in page stop working**. |
| `-Bonjour` | Stops this Mac advertising itself on the local network. **Other devices can no longer find it as an AirPlay receiver or see printers/folders it shares.** Restart to apply. |
| `-Umask` | New files and folders are readable only by you (`077` instead of `022`). **Other accounts, including an admin account from `06.Separate-Admin-Mac.py`, can't read files you create.** Restart to apply. |
| `-EncryptedDns` | Saves and opens a profile that sends DNS lookups encrypted to Quad9 (`nativehome.net` names still use your network's own DNS server). **You finish the install yourself** in System Settings > General > Device Management (macOS doesn't let scripts install profiles). |

> Some categories that exist on Windows/Fedora are deliberately absent: macOS protects camera/mic blocking and Bonjour/mDNS itself behind System Integrity Protection, so they can't be safely scripted. (`-Bonjour` only stops this Mac advertising itself, which is an ordinary setting.)

---

## 06.Separate-Admin-Mac.py — separate admin account (optional)

Moves your everyday account to a standard (non-admin) account, with a separate account for admin tasks. Run it **last**, after the other scripts, from your everyday account:

```bash
./06.Separate-Admin-Mac.py -Report                     # see where you stand - changes nothing
./06.Separate-Admin-Mac.py -NewAdmin localadmin        # create localadmin, then demote you
```

1. Shows the plan and asks you to type `YES`.
2. Creates the admin account (or reuses it if it exists). You're asked for its password, and for your own so it gets a **Secure Token** — without one it couldn't install macOS updates or unlock FileVault.
3. You type the new account's password again to prove it works.
4. Only then removes your account from the admin group. Any failed check stops before this point, leaving your account unchanged.

| Option | What it does |
|---|---|
| `-Run` | Does the steps above, asking for the admin account's name. Not needed when `-NewAdmin` is given. |
| `-NewAdmin NAME` | Short name of the admin account to create or reuse. |
| `-DemoteUser NAME` | The account to demote. Default: you. |
| `-Report` | Shows whether you're an admin and whether a separate admin account exists. Doesn't need admin rights, so it works after you're demoted. |
| `-RestoreDefaults` | Makes `-DemoteUser` an admin again. Run it from the admin account (`su localadmin` in Terminal): `./06.Separate-Admin-Mac.py -RestoreDefaults -DemoteUser YOURNAME`. |

The admin account is never deleted automatically — remove it in System Settings › Users & Groups if you no longer need it.

**Afterwards:**
- macOS asks for the admin account's name and password whenever something needs admin rights.
- `sudo` no longer works from your account — macOS's `sudo` only takes your own password. For admin work in Terminal, run `su localadmin` first, then `sudo`.
- `04.Update-Mac.py` and `05.Secure-Mac.py` need `sudo`, so run them from a `su localadmin` shell. Homebrew still belongs to your account, though, so run `brew` commands from your own account. Install macOS updates from System Settings › General › Software Update.
- Homebrew casks that use a `.pkg` installer need `sudo`, so they fail from your account.

---

## 07.Setup-CyberTools-Mac.py — cyber security tools (optional)

Installs tools picked from four menus: **Incident Response**, **OSINT**, **Security Testing** and **Desktop Bookmarks**. The same tools are used on all three platforms where possible. It needs Homebrew, which `01.Setup-Mac.py` installs. Run it before `06.Separate-Admin-Mac.py`, because many of the installs need admin rights.

```bash
./07.Setup-CyberTools-Mac.py -Run           # choose tools from the menus
./07.Setup-CyberTools-Mac.py -InstallAll    # no menus - install every tool
./07.Setup-CyberTools-Mac.py -Report        # what's missing - changes nothing
```

| Option | What it does |
|---|---|
| `-Run` | Asks which tools you want, then installs them. |
| `-InstallAll` | Skips the menus and installs every tool in every category. |
| `-Report` | Shows which tools are installed. It checks **every tool in the catalog**, so ones you'd skip show up as missing too. |

**Menu keys:** `A` = all tools in the category, `S` or Enter = skip it, `Q` = quit without installing anything, or numbers such as `1,3`.

**Incident Response** — tools for collecting and analysing evidence:

- Velociraptor, osquery, Volatility 3, YARA, capa, oletools, Cutter, ClamAV, ExifTool, Nmap, The Sleuth Kit and KnockKnock (shows what starts automatically).
- Microsoft's Mac versions of the Sysinternals tools: ProcDump, Process Explorer, ZoomIt, jcd and listent.
- Eric Zimmerman's command-line tools (e.g. `EvtxECmd`, `MFTECmd`). His graphical tools only run on Windows.
- Zeek, in place of NetworkMiner, which doesn't run natively on current macOS.
- Timelines and logs: Plaso (`log2timeline`), Hayabusa and Chainsaw (Windows event logs), Suricata (network traffic).
- Disks and files: bulk_extractor, TestDisk and PhotoRec, dc3dd, DB Browser for SQLite.
- Ghidra (reverse engineering; start it with `ghidraRun`) and MVT (checks phones for spyware).
- CyberChef (decodes and untangles data; `cyberchef` opens it in your browser and it works offline) and Lynis (audits this Mac's security: `sudo lynis audit system`).
- Memory and malware: MemProcFS (browse a Windows memory capture like a drive), YARA Forge rules (thousands of ready-made malware rules; scan with `yara-forge FILE`), Detect It Easy (identifies unknown files) and Hex Fiend (hex editor, in place of HxD).
- Browser, email and documents: Hindsight (browser history), extract-msg (saved Outlook emails) and peepdf (suspicious PDFs).
- Collecting evidence: UAC (from this Mac), mac_apt (examines Mac disk images), Acquire (from a disk image) and Dissect (searches disk images, with `target-query` and `target-shell`).
- Microsoft 365, Entra and Azure: Microsoft-Extractor-Suite (collects logs) and Monkey365 (reviews settings). They run in PowerShell 7 (`pwsh`) and ask you to sign in.

**OSINT** (open-source intelligence) — tools for researching people, domains and websites from public sources:

- **People and accounts:** Sherlock and Maigret (find a username across sites), GHunt (Google accounts), Instaloader (Instagram posts and metadata).
- **Domains and infrastructure:** theHarvester (emails, names and hosts), Amass and Subfinder (subdomains), dnstwist (lookalike and phishing domains), Shodan (internet-connected devices), httpx (which web servers are live).
- **Websites:** gowitness (screenshots; needs Chrome or Chromium), waybackpack (Wayback Machine history), gallery-dl (images from many sites), Tor Browser.
- **Analysis:** Maltego (link analysis), Google Earth Pro (geolocation).
- **Accounts needed:** Maltego asks you to sign in. Shodan needs an API key (`shodan init KEY`), and GHunt needs a Google login (`ghunt login`); use a separate account, not your own.

**Security Testing** — tools for testing systems you own or have permission to test:

- **Web apps:** Burp Suite Community, ZAP, sqlmap (SQL injection), ffuf (hidden pages), testssl.sh (TLS settings).
- **Vulnerabilities:** Nuclei, Trivy (containers and code).
- **Password recovery:** Hashcat, John the Ripper.

Metasploit, Hydra, aircrack-ng and similar tools are left out: a Kali virtual machine suits them better.

**Desktop Bookmarks** — makes a `Cyber Bookmarks` folder on your Desktop with the website folders you pick:

- **Threat Intelligence:** VirusTotal, AbuseIPDB, AlienVault OTX, MalwareBazaar, ThreatFox, URLhaus, GreyNoise, Cisco Talos, Hunt.io, Validin, ThreatHunt.app.
- **Malware and Phishing Analysis:** ANY.RUN, Hybrid Analysis, Joe Sandbox, Triage, urlscan.io, PhishTank, CyberChef, Unprotect Project.
- **Attack Techniques and Detection:** MITRE ATT&CK, MITRE D3FEND, LOLBAS, GTFOBins, LOLDrivers, Sigma rules, Detection.FYI, KQL Search.
- **Vulnerabilities:** CISA Known Exploited Vulnerabilities, NVD, CVE.org, EPSS, Exploit Database.
- **Incident Response:** NIST Incident Response, NIST Cybersecurity Framework, CISA StopRansomware, No More Ransom, ID Ransomware, SANS DFIR posters and cheat sheets, Awesome Incident Response, BlueTeam-Tools.
- **OSINT:** OSINT Framework, Bellingcat Toolkit, IntelTechniques, Have I Been Pwned, Shodan, Censys, crt.sh certificate search, DNSDumpster, Wayback Machine, SunCalc.
- **Training:** TryHackMe, Hack The Box, CyberDefenders, LetsDefend, KC7, Malware Traffic Analysis.
- **News:** The DFIR Report, BleepingComputer, Krebs on Security, SANS Internet Storm Center, CISA Advisories, The Hacker News.

Running it again refreshes these links and leaves anything you've added alone. Some sites need a free account. Don't upload confidential files to online scanners: many share what they're given.

**Where they come from:**

- **Python tools, using `uv`:** Volatility 3 (`vol`), oletools (`olevba` and others), Plaso, MVT, Sherlock, Maigret, GHunt, dnstwist, Shodan, waybackpack, Instaloader, Hindsight, extract-msg, peepdf, Dissect and Acquire.
- **Downloaded to `~/.local`:** Velociraptor, capa, Hayabusa, Chainsaw, CyberChef, gowitness, MemProcFS, the YARA Forge rules, Detect It Easy, UAC, mac_apt and the Zimmerman tools. `~/.local/bin` is added to your `PATH`, so open a new terminal to use them.
- **From the PowerShell Gallery:** Microsoft-Extractor-Suite and Monkey365. PowerShell is installed if it's missing.
- **From Homebrew:** everything else.

**Good to know:**

- **Hayabusa and Chainsaw** come with their detection rules. Picking them again replaces their whole folder, so don't keep your own files in it.
- **Plaso** is held at its October 2026 release, because newer versions of the libraries it uses break it. `04.Update-Mac.py` won't move it.
- **MVT** needs known spyware indicators before its first check: run `mvt-ios download-iocs`.
- **MemProcFS** also installs macFUSE, which you have to allow in System Settings > Privacy & Security and then restart. MemProcFS won't start without it. Open a capture with `memprocfs -device FILE -mount FOLDER`.
- **Microsoft-Extractor-Suite** makes an `Output` folder wherever you are when you load it, so go to your case folder first, then run `Import-Module Microsoft-Extractor-Suite`.
- **YARA Forge** needs YARA, which is also in this menu.
- **UAC** needs `sudo` and full paths, e.g. `sudo ~/.local/bin/uac -p ir_triage /path/to/case`. Give your terminal Full Disk Access first, or it will miss files.
- **ClamAV** needs virus definitions before its first scan: copy `$(brew --prefix)/etc/clamav/freshclam.conf.sample` to `freshclam.conf` in the same folder, delete its `Example` line, then run `freshclam`.
- `04.Update-Mac.py` updates the Homebrew and `uv` tools. To update the downloaded ones and the PowerShell modules, pick them again in this script.
- Only scan or investigate systems and people you're authorised to.

---

## MacSystemInfo.py — system information

Prints hardware, software, storage, power and display details using `system_profiler`.

```bash
./MacSystemInfo.py -Run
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

Each line is a complete command: copy one and paste it into Terminal. It always runs the latest version from the `main` branch. These scripts can change system settings and install software, so read a script before running it, and start with its `-Report` line where there is one. Add any other options from the sections above to the end.

### 01.Setup-Mac.py

```bash
# Show what would change (changes nothing)
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/01.Setup-Mac.py) -Report
# Run setup
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/01.Setup-Mac.py) -Run
```

### 02.Configure-Mac.py

This one needs the files in `Terminal/`, so it downloads the whole repository to a temporary folder.

```bash
# Show what would change (changes nothing)
d=$(mktemp -d) && curl -fsSL https://github.com/zonal-coyote-9/configs-desktop/archive/refs/heads/main.tar.gz | tar xz -C "$d" && python3 "$d/configs-desktop-main/Mac/02.Configure-Mac.py" -Report
# Apply the settings
d=$(mktemp -d) && curl -fsSL https://github.com/zonal-coyote-9/configs-desktop/archive/refs/heads/main.tar.gz | tar xz -C "$d" && python3 "$d/configs-desktop-main/Mac/02.Configure-Mac.py" -Run
```

### 04.Update-Mac.py

```bash
# Show pending updates (installs nothing)
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/04.Update-Mac.py) -Report
# Install updates - may restart the Mac
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/04.Update-Mac.py) -Run
```

### 05.Secure-Mac.py

```bash
# Show what would change (changes nothing)
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/05.Secure-Mac.py) -All -Report
# Apply every standard category
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/05.Secure-Mac.py) -All
```

### 06.Separate-Admin-Mac.py

```bash
# Show where you stand (changes nothing)
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/06.Separate-Admin-Mac.py) -Report
# Create the admin account, then demote yours
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/06.Separate-Admin-Mac.py) -Run
```

### 07.Setup-CyberTools-Mac.py

```bash
# Show which tools are installed (changes nothing)
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/07.Setup-CyberTools-Mac.py) -Report
# Choose tools and install them
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/07.Setup-CyberTools-Mac.py) -Run
```

### MacSystemInfo.py

```bash
# Print system information
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Mac/MacSystemInfo.py) -Run
```

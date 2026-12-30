# Fedora

Scripts for setting up, configuring, updating and hardening **Fedora Workstation (GNOME)**. They're numbered in the order you'd run them on a new machine:

| Step | Script | When to run it |
|---|---|---|
| 1 | [01.Setup-Fedora.sh](01.Setup-Fedora.sh) | Once, right after a fresh Fedora install |
| 2 | [02.Configure-Fedora.sh](02.Configure-Fedora.sh) | Once, after setup |
| 4 | [04.Update-Fedora.sh](04.Update-Fedora.sh) | Any time, for recurring updates |
| 5 | [05.Secure-Fedora.sh](05.Secure-Fedora.sh) | Any time after setup (optional) |
| 6 | [06.Separate-Admin-Fedora.sh](06.Separate-Admin-Fedora.sh) | Once, last (optional) |
| 7 | [07.Setup-CyberTools-Fedora.sh](07.Setup-CyberTools-Fedora.sh) | Any time after setup, before 06 (optional) |

## Requirements

- Fedora Workstation with GNOME and `dnf`.
- Run scripts 01, 02, 04 and 07 as your **normal user** (they use `sudo` themselves where needed). Run 05 and 06 with `sudo`.
- Run 01 and 02 from a terminal **inside your GNOME session** — GNOME settings and extensions need it.
- All scripts are safe to re-run: steps that are already done are skipped or re-applied with the same result.

If a script won't run, make it executable first: `chmod +x *.sh`.

Running any script with no options just shows its help — nothing changes until you pass `-Run` (or the script's own options). Options work with one dash or two and in any capitalization, so `-InstallAll` and `--install-all` are the same.

Every script also has **`-Report`**: it compares this machine with what the script would do and prints a table of each item's expected and current value, with the differences listed at the end. It changes nothing and doesn't prompt; for 01, 02, 04 and 07 it doesn't need `sudo` either.

---

## 01.Setup-Fedora.sh — first-run setup

Gets a freshly installed Fedora system ready:

1. Sets the hostname (see `-MachineName` below).
2. Adds the RPM Fusion repositories (for codecs and drivers Fedora doesn't ship) and upgrades the whole system.
3. **Reboots if the upgrade needs it**, after a 10-second countdown (Ctrl+C cancels). Just run the script again afterwards — it picks up where it left off.
4. Asks which apps you want from a menu per category: Comms, Media, Office Apps, Utilities, Cloud Storage, Dev, Creative, Others and AI. This comes *after* the reboot check, so you only answer once. Everything after this runs unattended.
5. Switches Flatpak to Flathub and installs your picks (Flathub or `dnf`). VS Code comes from Microsoft's own repository; picking Wireshark also adds you to the `wireshark` group so you can capture packets.
6. Always installs: git and archive tools (7-Zip, unrar), Microsoft core fonts, AppImage support, AMD graphics drivers with hardware video acceleration, full multimedia codecs, GNOME Tweaks and a set of GNOME extensions (Dash to Panel, Blur my Shell, Just Perfection, Bluetooth Battery Meter, Background Logo).

```bash
./01.Setup-Fedora.sh -Run                               # asks for everything
./01.Setup-Fedora.sh -InstallAll                        # no app menus - install every app
./01.Setup-Fedora.sh -MachineName dev-laptop -InstallAll       # no prompts except sudo's password
./01.Setup-Fedora.sh -Report                            # what's missing - changes nothing
```

| Option | What it does |
|---|---|
| `-Run` | Runs setup, asking for anything not given on the command line. Not needed when `-MachineName` or `-InstallAll` is given. |
| `-MachineName NAME` | Hostname to set. Without it you're asked every run — passing it saves answering again after the mid-setup reboot. The "pretty" name is used as typed; the system hostname gets a cleaned-up version (`Tim's Laptop` → `tims-laptop`). |
| `-InstallAll` | Skips the app menus and installs every app in every category. |
| `-Report` | Checks the hostname, RPM Fusion, pending updates, Flathub, **every app in the catalog** (there are no menus in a report, so apps you'd skip show up as missing too), the codec/driver/font packages and the GNOME extensions. Add `-MachineName` to check a specific hostname. |

**Menu keys:** `A` = all apps in the category, `S` or Enter = skip it, `Q` = quit, or numbers such as `1,3`.

**Functions tools**, in the Utilities menu, are this repo's own commands such as `genpass` and `group-downloads` — see [Functions](../Functions/README.md). They're installed from GitHub with `uv`.

**About the AI menu:** Claude and ChatGPT have no official Linux desktop apps, so choosing them adds an app-grid icon that opens claude.ai / chatgpt.com in your browser. Claude Code is installed properly, with Anthropic's official installer.

> The Adobe Acrobat Reader Flatpak wraps Adobe's Linux app, which hasn't been updated since 2013. GNOME's built-in document viewer is a maintained alternative.

When it finishes, run `02.Configure-Fedora.sh -Run`, then log out and back in so extensions and group changes take effect.

---

## 02.Configure-Fedora.sh — preference settings

Applies preferences for your account:

- Minimize/maximize buttons on windows.
- 24-hour clock in the top bar and in file-picker dialogs.
- Firefox searches with DuckDuckGo (a policy in `policies.json` that sets the default once; you can still change it). Needs Firefox 139 or later; doesn't apply to the Flatpak Firefox. Developer tools stay on.
- 90% opacity and the **One Half Dark** palette for the default Ptyxis terminal profile. Close and reopen Ptyxis to see the palette.
- The shell prompt shared with the Mac and Windows setups, `user@host|HH:MM:SS|MM/DD/YY /full/path $`, plus `ls` colours that match the Mac. It's installed as `~/.bashrc.d/prompt.sh`; your `~/.bashrc` isn't replaced.
- Stops GNOME Software starting in the background at every login (updates are handled by `04.Update-Fedora.sh`).
- **AirPlay speaker discovery**, so AirPlay speakers on your network appear in Sound settings. This is permanent (it survives reboots). On Fedora 43 and later it uses Fedora's `pipewire-config-raop` package; on older releases it writes the same setting to `~/.config/pipewire/`. The audio services restart once, so sound drops for about a second.

```bash
./02.Configure-Fedora.sh -Run        # apply the settings
./02.Configure-Fedora.sh -Report     # which settings would change - changes nothing
```

It refuses to run as root or outside a desktop session, with an explanation.

> Unlike the Mac and Windows scripts, there's no option to move Desktop, Documents and Downloads into cloud storage: Proton Drive doesn't have a Linux sync app yet (Proton has said one is in development). It'll be added once there is one.

---

## 04.Update-Fedora.sh — recurring updates

Updates everything in one go:

1. System packages (`dnf update`).
2. Flatpak apps.
3. Command-line tools installed with `uv`.
4. Device firmware (`fwupdmgr`) — this step may ask you to confirm.
5. Cleans the package cache and removes packages nothing needs any more.

```bash
./04.Update-Fedora.sh -Run
./04.Update-Fedora.sh -Report     # pending updates, orphaned packages, reboot needed - changes nothing
```

`uv` keeps its tools per account, so if you use a separate admin account, run `uv tool upgrade --all` from your everyday account instead.

> **Reboots immediately, without a countdown,** if the updates need it — save your work first.

---

## 05.Secure-Fedora.sh — security hardening (optional)

Applies reversible security settings in independent categories. Must be run with `sudo`. Each category has three modes:

- **Harden** (default): applies the settings.
- **`-Report`**: changes nothing; prints a table of each setting's expected and actual value, with mismatches listed at the end.
- **`-RestoreDefaults`**: puts the selected categories back to Fedora's out-of-box settings.

```bash
sudo ./05.Secure-Fedora.sh -All -Report       # see what would change - start here
sudo ./05.Secure-Fedora.sh -All               # apply every standard category
sudo ./05.Secure-Fedora.sh -Firewall -Ssh -Sudo -SELinux
sudo ./05.Secure-Fedora.sh -Ssh -Sudo -RestoreDefaults
sudo ./05.Secure-Fedora.sh -Help              # full reference
```

| Category | What hardening does |
|---|---|
| `-Firewall` | firewalld on, dropped packets logged. Warns if the default zone is "trusted". |
| `-SELinux` | SELinux set to Enforcing. Also reports whether Secure Boot and kernel lockdown are on (they can only be turned on in the PC's UEFI settings). |
| `-Luks` | Reports whether the disk is encrypted. It can't be turned on after install — reinstall with "Encrypt my data" ticked. |
| `-Ssh` | Turns the SSH server off. With `-KeepSsh`, keeps it on but hardened: no root login, key-only sign-in if keys are set up (add `-KeepPasswordAuth` to keep passwords). |
| `-NetworkDiscovery` | Turns off Avahi/mDNS and LLMNR network discovery. |
| `-Sudo` | sudo always asks for your password and logs every command to `/var/log/sudo.log`. |
| `-Services` | Disables rarely needed network services (rpcbind, NFS server, telnet, Samba, GNOME Remote Desktop) and automatic adding of network printers (cups-browsed). Removes telnet, TFTP, SNMP and FTP servers if installed. |
| `-Lockscreen` | 10-minute idle lock, no automounting of USB drives and no notifications on the lock screen (locked so users can't change them), automatic login off. The login screen asks for your user name instead of listing accounts. |
| `-Audit` | Installs and enables `auditd`, with rules watching account files, sudo configuration, logins and privileged commands, plus the RHEL 9 STIG's rules for kernel modules, mounts, permission changes, failed file access and time changes. Audit log files raised to 32 MB. |
| `-CredentialHardening` | Passwords must be 14+ characters with 3 of 4 character types and can't repeat any of your last 10; 15-minute lockout after 10 wrong attempts. |
| `-AttackSurfaceExtras` | Kernel and network hardening settings (including the RHEL 9 STIG's: no source routing or ICMP redirects, unprivileged BPF and kexec off), core dumps off, rare filesystems blocked, Ctrl+Alt+Del reboot disabled. Restore takes full effect after a reboot. |
| `-Privacy` | Turns off automatic crash reporting, network connectivity checks, recent-files tracking and dnf's weekly anonymous "count me" ping (Fedora 41+). |
| `-AutoUpdate` | Installs security updates automatically every day (never reboots by itself). |
| `-Firefox` | Firefox privacy policies: telemetry off, third-party cookies blocked, local IP address hidden from WebRTC, DNS-over-HTTPS on (except `nativehome.net`, so home lab names keep working), TLS 1.2 minimum, pop-up blocker locked on. |
| `-Sysmon` | Installs Microsoft's Sysmon for Linux with a standard baseline configuration (downloads from Microsoft/GitHub). |
| `-DnfUpdate` / `-FlatpakUpdate` | Installs pending updates. `-Report` shows how many are pending. |

**Opt-in categories** — not included in `-All`; you must name them:

| Category | What it does |
|---|---|
| `-EncryptedDns` | Sends all DNS lookups encrypted (DNS-over-TLS) to Quad9. Your network's own domain, e.g. `nativehome.net`, still uses its DNS server. **Reconnect to the network (or restart) to apply fully.** |
| `-PrivacyStrict` | Turns off location services and blocks the webcam — **breaks Zoom, Teams and other video apps** until restored. |
| `-FirefoxStrict` | Stricter Firefox policies, including HTTPS-only mode, which **breaks plain-HTTP sites**, and no site requests for your location. |

---

## 06.Separate-Admin-Fedora.sh — separate admin account (optional)

Moves your everyday account to a standard (non-admin) account, with a separate account for admin tasks. Run it **last**, after the other scripts (01 and 02 need your account to have `sudo`), from your everyday account:

```bash
./06.Separate-Admin-Fedora.sh -Report                       # see where you stand - changes nothing
sudo ./06.Separate-Admin-Fedora.sh -NewAdmin localadmin     # create localadmin, then demote you
```

1. Shows the plan and asks you to type `YES`.
2. Creates the admin account in the `wheel` group (or reuses it). You set its password with `passwd`, typed twice; if that fails, the half-created account is removed again.
3. Checks the account has a password and that sudo really gives it full rights.
4. Only then removes your account from `wheel`. Any failed check stops before this point, leaving your account unchanged. It also warns if a sudoers rule still gives your account full rights.

| Option | What it does |
|---|---|
| `-Run` | Does the steps above, asking for the admin account's name. Not needed when `-NewAdmin` is given. |
| `-NewAdmin NAME` | Name of the admin account to create or reuse. |
| `-DemoteUser NAME` | The account to demote. Default: the user who ran `sudo`. |
| `-Report` | Shows whether you're in `wheel` and whether a separate admin account exists. Doesn't need `sudo`, so it works after you're demoted. |
| `-RestoreDefaults` | Puts `-DemoteUser` back in `wheel`. Run it from the admin account (`su localadmin` in a terminal): `sudo ./06.Separate-Admin-Fedora.sh -RestoreDefaults -DemoteUser YOURNAME`. |

The admin account is never deleted automatically — remove it with `sudo userdel -r NAME` if you no longer need it.

**Afterwards:**
- Log out and back in to finish. Terminals that are already open keep `sudo` until you do.
- GNOME's admin prompts (Software updates, Settings) ask for the admin account's password.
- `sudo` no longer works from your account. For admin work in a terminal, run `su localadmin` first, then `sudo` — that's also how to run `04.Update-Fedora.sh` and `05.Secure-Fedora.sh`.

---

## 07.Setup-CyberTools-Fedora.sh — cyber security tools (optional)

Installs tools picked from four menus: **Incident Response**, **OSINT**, **Security Testing** and **Desktop Bookmarks**. The same tools are used on all three platforms where possible. Run it as your normal user. Run it before `06.Separate-Admin-Fedora.sh`, because many of the installs need admin rights.

```bash
./07.Setup-CyberTools-Fedora.sh -Run           # choose tools from the menus
./07.Setup-CyberTools-Fedora.sh -InstallAll    # no menus - install every tool
./07.Setup-CyberTools-Fedora.sh -Report        # what's missing - changes nothing
```

| Option | What it does |
|---|---|
| `-Run` | Asks which tools you want, then installs them. |
| `-InstallAll` | Skips the menus and installs every tool in every category. |
| `-Report` | Shows which tools are installed. It checks **every tool in the catalog**, so ones you'd skip show up as missing too. |

**Menu keys:** `A` = all tools in the category, `S` or Enter = skip it, `Q` = quit without installing anything, or numbers such as `1,3`.

**Incident Response** — tools for collecting and analysing evidence:

- Velociraptor, osquery, Volatility 3, YARA, capa, oletools, Cutter, ClamAV, ExifTool, Nmap, The Sleuth Kit and chkrootkit.
- Microsoft's Linux versions of the Sysinternals tools: ProcDump, Process Monitor and Sysmon. Sysmon is installed but doesn't start recording until you set it up with `sudo sysmon -accepteula -i`.
- Eric Zimmerman's command-line tools (e.g. `EvtxECmd`, `MFTECmd`). His graphical tools only run on Windows.
- NetworkMiner, which opens saved captures here; use Wireshark to capture.
- Timelines and logs: Plaso (`log2timeline`), Hayabusa and Chainsaw (Windows event logs), Suricata (network traffic).
- Disks and files: Foremost (in place of bulk_extractor, which Fedora doesn't package), TestDisk and PhotoRec, dc3dd, DB Browser for SQLite.
- Ghidra (reverse engineering) and MVT (checks phones for spyware).
- CyberChef (decodes and untangles data; `cyberchef` opens it in your browser and it works offline) and Lynis (audits this machine's security: `sudo lynis audit system`).
- Memory and malware: MemProcFS (browse a memory capture like a drive), YARA Forge rules (thousands of ready-made malware rules; scan with `yara-forge FILE`), Detect It Easy (identifies unknown files) and GHex (hex editor, in place of HxD).
- Browser, email and documents: Hindsight (browser history), extract-msg (saved Outlook emails) and peepdf (suspicious PDFs).
- Collecting evidence: UAC (from this machine), Acquire (from a disk image) and Dissect (searches disk images, with `target-query` and `target-shell`).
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

Running it again refreshes these links and leaves anything you've added alone. GNOME doesn't show icons on the desktop itself, so open the folder from Files. Some sites need a free account. Don't upload confidential files to online scanners: many share what they're given.

**Where they come from:**

- **Fedora or Flathub:** YARA, Cutter, ClamAV, ExifTool, Nmap, The Sleuth Kit, chkrootkit, Foremost, TestDisk, dc3dd, Ghidra, Suricata, DB Browser for SQLite, Lynis, GHex, Detect It Easy, Subfinder, Tor Browser, Google Earth Pro, and all the Security Testing tools except sqlmap.
- **Their makers' repositories, added when picked:** osquery and the Sysinternals tools.
- **Python tools, using `uv`:** Volatility 3 (`vol`), oletools (`olevba` and others), Plaso, MVT, sqlmap, gallery-dl, Sherlock, Maigret, GHunt, theHarvester, dnstwist, Shodan, waybackpack, Instaloader, Hindsight, extract-msg, peepdf, Dissect and Acquire.
- **Downloaded to `~/.local`:** Velociraptor, capa, Hayabusa, Chainsaw, CyberChef, NetworkMiner, Amass, httpx, gowitness, MemProcFS, the YARA Forge rules, UAC and the Zimmerman tools.
- **From the PowerShell Gallery:** Microsoft-Extractor-Suite and Monkey365. If PowerShell is missing, it's installed from Microsoft's GitHub releases.
- **maltego.com:** Maltego. Its package isn't signed, so `dnf` can't check who made it. Picking it also turns on Adoptium's repository, for the Java 17 it needs.

**Good to know:**

- **Hayabusa and Chainsaw** come with their detection rules. Picking them again replaces their whole folder, so don't keep your own files in it.
- **Plaso** is held at its October 2026 release, because newer versions of the libraries it uses break it. `04.Update-Fedora.sh` won't move it.
- **MVT** needs known spyware indicators before its first check: run `mvt-ios download-iocs`.
- **MemProcFS** opens a capture with `memprocfs -device FILE -mount FOLDER`.
- **Microsoft-Extractor-Suite** makes an `Output` folder wherever you are when you load it, so go to your case folder first, then run `Import-Module Microsoft-Extractor-Suite`.
- **YARA Forge** needs YARA, which is also in this menu.
- **UAC** needs `sudo` and full paths, e.g. `sudo ~/.local/bin/uac -p ir_triage /path/to/case`.
- **ClamAV** needs virus definitions before its first scan: run `sudo freshclam`.
- `04.Update-Fedora.sh` updates the `dnf`, Flatpak and `uv` tools. To update Maltego, PowerShell and its modules, and the ones downloaded to `~/.local`, pick them again in this script.
- Only scan or investigate systems and people you're authorised to.

---

## Terminal/

Terminal files installed by `02.Configure-Fedora.sh` — not run directly:

| File | What it is |
|---|---|
| `prompt.sh` | The shared prompt and `ls` colours. Installed to `~/.bashrc.d/`. |
| `One Half Dark.palette` | The shared colour scheme as a Ptyxis palette. Installed to `~/.local/share/org.gnome.Ptyxis/palettes/`. |

---

## Run directly from GitHub

Each line is a complete command: copy one and paste it into a terminal. It always runs the latest version from the `main` branch. These scripts can change system settings and install software, so read a script before running it, and start with its `-Report` line where there is one. Add any other options from the sections above to the end; for the `sudo` lines, put them inside the closing quote.

### 01.Setup-Fedora.sh

```bash
# Show what would change (changes nothing)
bash <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/01.Setup-Fedora.sh) -Report
# Run setup - if it reboots, run it again afterwards
bash <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/01.Setup-Fedora.sh) -Run
```

### 02.Configure-Fedora.sh

This one needs the files in `Terminal/`, so it downloads the whole repository to a temporary folder.

```bash
# Show what would change (changes nothing)
d=$(mktemp -d) && curl -fsSL https://github.com/zonal-coyote-9/configs-desktop/archive/refs/heads/main.tar.gz | tar xz -C "$d" && bash "$d/configs-desktop-main/Fedora/02.Configure-Fedora.sh" -Report
# Apply the settings
d=$(mktemp -d) && curl -fsSL https://github.com/zonal-coyote-9/configs-desktop/archive/refs/heads/main.tar.gz | tar xz -C "$d" && bash "$d/configs-desktop-main/Fedora/02.Configure-Fedora.sh" -Run
```

### 04.Update-Fedora.sh

```bash
# Show pending updates (installs nothing)
bash <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/04.Update-Fedora.sh) -Report
# Install updates - may reboot without a countdown
bash <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/04.Update-Fedora.sh) -Run
```

### 05.Secure-Fedora.sh

```bash
# Show what would change (changes nothing)
sudo bash -c 'bash <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/05.Secure-Fedora.sh) -All -Report'
# Apply every standard category
sudo bash -c 'bash <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/05.Secure-Fedora.sh) -All'
```

### 06.Separate-Admin-Fedora.sh

```bash
# Show where you stand (changes nothing)
bash <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/06.Separate-Admin-Fedora.sh) -Report
# Create the admin account, then demote yours
sudo bash -c 'bash <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/06.Separate-Admin-Fedora.sh) -Run'
```

### 07.Setup-CyberTools-Fedora.sh

```bash
# Show which tools are installed (changes nothing)
bash <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/07.Setup-CyberTools-Fedora.sh) -Report
# Choose tools and install them
bash <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/07.Setup-CyberTools-Fedora.sh) -Run
```

# Windows

PowerShell scripts for setting up, configuring, updating and hardening Windows 11. They're numbered in the order you'd run them on a new machine:

| Step | Script | When to run it | Run as |
|---|---|---|---|
| 1 | [01.Setup-Windows.ps1](01.Setup-Windows.ps1) | Once, right after a fresh Windows install | Administrator recommended |
| 2 | [02.Configure-Windows.ps1](02.Configure-Windows.ps1) | Once, after setup | Your normal user |
| 4 | [04.Update-Windows.ps1](04.Update-Windows.ps1) | Any time, for recurring updates | Administrator |
| 5 | [05.Secure-Windows.ps1](05.Secure-Windows.ps1) | Any time after setup (optional) | Administrator |
| 6 | [06.Separate-Admin-Windows.ps1](06.Separate-Admin-Windows.ps1) | Once, last (optional) | Administrator (`-Report`: any) |
| 7 | [07.Setup-CyberTools-Windows.ps1](07.Setup-CyberTools-Windows.ps1) | Any time after setup, before 06 (optional) | Administrator recommended (`-Report`: any) |
| – | [New-EdgeProfile.ps1](New-EdgeProfile.ps1) | Any time | Your normal user |

## Before you start

If Windows blocks the scripts, run this once in PowerShell:

```powershell
Set-ExecutionPolicy RemoteSigned -Scope CurrentUser
```

Files downloaded from the internet may also need unblocking:

```powershell
Unblock-File .\01.Setup-Windows.ps1
```

To open an Administrator PowerShell: right-click **Terminal** (or PowerShell) › **Run as administrator**.

All scripts are safe to re-run: steps that are already done are skipped or re-applied with the same result. Running any script with no parameters just shows its help — nothing changes until you pass `-Run` (or the script's own parameters). Run `Get-Help .\<script>.ps1 -Full` for the complete built-in help.

Every script also has **`-Report`**: it compares this PC with what the script would do and prints a table of each item's expected and current value, with the differences listed at the end. It changes nothing and doesn't prompt; for 01, 02, 06 and 07 it doesn't need Administrator either.

---

## 01.Setup-Windows.ps1 — first-run setup

1. Offers to rename the PC (see `-MachineName` below). Renaming needs an Administrator shell and takes effect after a restart.
2. Asks which apps you want from a menu per category — Comms, Media, Office Apps, Utilities, Cloud Storage, Dev, Creative, Others and AI — then installs them, mostly with `winget`. Any failures are reported as warnings.
3. Runs some environment-specific steps (see the note below).

```powershell
.\01.Setup-Windows.ps1 -Run                                  # asks for everything
.\01.Setup-Windows.ps1 -InstallAll                           # no app menus - install every app
.\01.Setup-Windows.ps1 -MachineName WORKSTATION-01 -InstallAll   # no prompts at all
.\01.Setup-Windows.ps1 -Run -SkipPostInstallSteps            # stop after the app installs
.\01.Setup-Windows.ps1 -Report                               # what's missing - changes nothing
```

| Parameter | What it does |
|---|---|
| `-Run` | Runs setup, asking for anything not given on the command line. Not needed when `-MachineName` or `-InstallAll` is given. |
| `-MachineName NAME` | Renames the PC, even if it was renamed before (letters, digits, hyphens; max 15 characters). Without it, you're only asked while the PC still has its default `DESKTOP-XXXXXXX` / `LAPTOP-XXXXXXX` name. |
| `-InstallAll` | Skips the app menus and installs every app in every category. |
| `-SkipPostInstallSteps` | Stops after the app installs, skipping the Terminal settings link below. |
| `-Report` | Changes nothing. Checks the computer name, **every app in the catalog** (there are no menus in a report, so apps you'd skip show up as missing too) and, unless `-SkipPostInstallSteps` is given, the Windows Terminal settings link into Proton Drive. Doesn't need Administrator. Faster if the `Microsoft.WinGet.Client` PowerShell module is installed; otherwise it asks winget about each app in turn. |

**Menu keys:** `A` = all apps in the category, `S` or Enter = skip it, `Q` = quit without installing anything, or numbers such as `1,3`.

**Functions tools**, in the Utilities menu, are this repo's own commands such as `genpass` and `group-downloads` — see [Functions](../Functions/README.md). They're installed from GitHub with `uv`, which also installs Git if it's missing.

> **Post-install step:** after the apps, the script runs [Terminal/TermSetup.ps1](Terminal/TermSetup.ps1), which links Windows Terminal's settings into your Proton Drive so they sync between machines. Proton Drive must be installed, signed in and syncing first — if it isn't, that step stops with a message. Use `-SkipPostInstallSteps` to leave it out.

When it finishes, run `02.Configure-Windows.ps1 -Run`.

---

## 02.Configure-Windows.ps1 — preference settings

Applies preferences for your account (no Administrator rights needed):

- 24-hour time across Windows, including the taskbar clock.
- File extensions always shown in File Explorer (also helps you spot disguised files like `invoice.pdf.exe`).
- Checks that Edge searches with DuckDuckGo and has developer tools available. Windows only lets managed (work or school) PCs set Edge's search engine by policy, so if it isn't DuckDuckGo the script tells you to change it at `edge://settings/search`.
- The terminal look shared with the Mac and Fedora setups: installs the PowerShell profile from [Terminal/](Terminal/) for PowerShell 7 and Windows PowerShell, and sets Windows Terminal's default colour scheme to **One Half Dark** with Cascadia Mono 12. Other Terminal settings are left alone. An existing profile or settings file is backed up as `.bak` first.
  - The Terminal step needs **PowerShell 7** (run the script with `pwsh`), and Windows Terminal must have been opened once so its settings file exists. If either is missing, it says so and skips that step.
  - Colour for files and folders needs PowerShell 7.2 or later; Windows PowerShell gets the prompt only.
- **Folder redirection (optional):** moves Desktop, Documents and Downloads into a cloud storage folder so they sync, the same way as the Mac script's `--cloudstorage`.

```powershell
.\02.Configure-Windows.ps1 -Run                         # asks whether to redirect folders (Enter = no)
.\02.Configure-Windows.ps1 -CloudStorage 'Proton Drive' # redirect into Proton Drive without asking
.\02.Configure-Windows.ps1 -CloudStorage None           # skip redirection without asking
.\02.Configure-Windows.ps1 -Report                      # which settings would change - changes nothing
```

| Parameter | What it does |
|---|---|
| `-Run` | Applies the settings, asking about folder redirection. Not needed when `-CloudStorage` is given. |
| `-CloudStorage NAME` | `'Proton Drive'`, `'iCloud Drive'`, or `'None'`. Case and spacing don't matter (`proton`, `icloud` work). |
| `-Report` | Compares every setting with what the script would set: time format, file extensions, the PowerShell profiles and the Terminal colour scheme and font (from PowerShell 7). Folder redirection is only compared when you also give `-CloudStorage NAME`. |

**About folder redirection:**
- The provider's app must already be installed, signed in and synced. The script only uses a sync folder that the app has registered with Windows, so a folder left behind by an uninstalled app isn't used. If none is found, redirection is skipped with a message.
- It uses the same layout as the Mac: `Desktop`, `Documents`, and `Documents\Downloads` in the cloud.
- Folders are moved the way Windows itself does it (the same setting as a folder's Properties › Location tab), not with links.
- A file that already exists in the cloud folder is never overwritten. If anything can't be moved, that folder stays where it is, with those files still inside.
- A folder that's already somewhere other than its default location (for example in another provider's sync folder) is skipped, so files are never pulled out of another sync folder. To move it, first use **Restore Default** on its Properties › Location tab, then re-run.
- Windows' built-in OneDrive often backs up Desktop and Documents by redirecting them into OneDrive, so they'd be skipped for that reason. Turn that off first in OneDrive's settings (**Sync and back up › Manage back up**), which moves them back to their default locations.

Sign out and back in to see the changes everywhere.

---

## 04.Update-Windows.ps1 — recurring updates

Installs pending Windows Update updates, triggers Microsoft Store app updates, and upgrades every app `winget` manages and every tool installed with `uv`. This script is standalone and does not require `05.Secure-Windows.ps1`.

```powershell
.\04.Update-Windows.ps1 -Run      # install updates
.\04.Update-Windows.ps1 -Report   # just show what's pending
```

`uv` keeps its tools per account, so if you use a separate admin account, run `uv tool upgrade --all` from your everyday account instead.

Some Windows updates need a restart to finish; the script tells you if one is needed.

---

## 05.Secure-Windows.ps1 — security hardening (optional)

Applies reversible security settings in independent categories. Run it from an Administrator PowerShell. Each category has three modes:

- **Harden** (default): applies the settings.
- **`-Report`**: changes nothing; prints a table of each setting's expected and actual value, with mismatches listed at the end.
- **`-RestoreDefaults`**: puts the selected categories back to Windows' out-of-box settings.

Many settings come from the DISA Windows 11 STIG (plus the Defender Antivirus, Windows Firewall and Edge STIGs). Their rule IDs (for example `WN11-CC-000038`) appear in the `-Report` table. Settings that only make sense in a DoD or domain environment, or that would clash with OneDrive, Microsoft account sign-in or `06.Separate-Admin-Windows.ps1`, are left out. Some changes (VBS, SEHOP, TCP/IP settings) apply after a reboot.

```powershell
.\05.Secure-Windows.ps1 -All -Report        # see what would change - start here
.\05.Secure-Windows.ps1 -All                # apply every standard category
.\05.Secure-Windows.ps1 -Defender -Firewall -Smb -Uac
.\05.Secure-Windows.ps1 -Uac -Rdp -RestoreDefaults
```

| Category | What hardening does |
|---|---|
| `-Defender` | Real-time, behavior, download, script, USB-drive and email scanning; cloud protection at the High block level; blocking of potentially unwanted apps; Controlled Folder Access (ransomware protection); and 13 attack-surface reduction rules in block mode. Controlled Folder Access can block apps from saving to Documents/Pictures until you allow them. Warns if Tamper Protection is off; only the Windows Security app can turn it on. |
| `-Firewall` | Firewall on for all network types, incoming connections blocked by default, dropped and successful connections logged (16 MB log). |
| `-BitLocker` | Turns on drive encryption (needs a TPM). **Back up the recovery key.** Restore decrypts the drive (slow; warns first). |
| `-Smb` | Turns off the outdated SMBv1 file-sharing protocol and requires signed SMB connections; guest (no-password) access to shares blocked. |
| `-NetworkDiscovery` | Turns off LLMNR and NetBIOS name discovery; ignores source-routed packets, ICMP redirects and NetBIOS name-release requests. Lists any `netsh portproxy` forwarding for you to review (never removes it). |
| `-Uac` | UAC set to "Always notify". |
| `-Services` | Disables the Remote Registry and Windows Media Player network sharing services. |
| `-Rdp` | Turns Remote Desktop off. With `-KeepRdp`, keeps it on but requires Network Level Authentication, high encryption and a password at every connection, with no saved passwords or drive redirection. |
| `-Ssh` | Turns the OpenSSH Server off, if installed. With `-KeepSsh`, keeps it on but hardened: key-only sign-in if keys are set up (add `-KeepPasswordAuth` to keep passwords). |
| `-Lockscreen` | Locks after 10 minutes idle, password required when waking from sleep, automatic sign-in off, AutoPlay/AutoRun off (including phones and cameras); no camera, slideshow or notifications on the lock screen. |
| `-Audit` | 20 audit categories at STIG levels: sign-ins, account and group changes, privilege use, programs started (with their command line), USB storage, policy and firewall-rule changes, and system integrity. Raises the Security log to 1 GB and the Application and System logs to 32 MB. |
| `-CredentialHardening` | Passwords must be 14+ characters and meet complexity rules (3 of 4 character types); 15-minute lockout after 10 wrong attempts; Guest account off; older, weaker sign-in protocols (LM/NTLMv1) refused; anonymous account listing blocked; `.vbs`/`.js` scripts blocked. Also: no plain-text passwords in memory (WDigest), stronger NTLM sessions, Windows Hello PIN of 6+ digits, no automatic sign-in after updates, admin accounts not listed at the UAC prompt (with a separate admin account, you type its user name too). |
| `-AttackSurfaceExtras` | Blocks connections to known-malicious sites (Defender Network Protection), removes PowerShell 2.0, turns on PowerShell logging, turns off mDNS and Remote Assistance. Also: exploit protections (SEHOP, DEP), SmartScreen for downloaded apps, no elevated installers, no printing over HTTP, WinRM limited to encrypted sign-in, and IIS, SNMP, Telnet and TFTP removed if installed. |
| `-Privacy` | Diagnostic data reduced to the minimum, ads and suggestions off, activity history, Recall, web search in Start, Cortana and Copilot off, recent-documents history off. Also turns off telemetry from PowerShell 7, the .NET CLI and winget. |
| `-Edge` | Microsoft Edge security/privacy policies (SmartScreen, tracking prevention, third-party cookies blocked, telemetry off, local IP address hidden from WebRTC, dangerous downloads and pop-ups blocked, TLS 1.2 minimum, etc.). |
| `-Sysmon` | Installs Microsoft Sysmon with the widely used SwiftOnSecurity configuration (downloads from Microsoft/GitHub). |
| `-WindowsUpdate` / `-StoreApps` / `-WingetUpdate` | Installs pending updates (what `04.Update-Windows.ps1` runs). |

**Opt-in categories** — not included in `-All`; you must name them:

| Category | What it does |
|---|---|
| `-Vbs` | Turns on virtualization-based security and memory integrity, plus Credential Guard on Enterprise/Education (not available on Pro). Needs a reboot. Memory integrity can **stop older drivers from loading**; check Windows Security > Device security afterwards. |
| `-PrivacyStrict` | Turns off location services and blocks camera and microphone for all apps — **breaks Teams, Zoom and other video apps** until restored. |
| `-EdgeStrict` | Stricter Edge policies, including HTTPS-only mode (**breaks plain-HTTP sites**) and no clicking through certificate warnings (**blocks self-signed internal sites** unless their root certificate is trusted). SmartScreen warnings can't be clicked through, and Basic sign-in is off, so **homelab devices with a Basic sign-in page stop working**. Sites can't ask for location, USB or Bluetooth. |

---

## 06.Separate-Admin-Windows.ps1 — separate admin account (optional)

Moves your everyday account to a standard (non-admin) account, with a separate local account for admin tasks. Run it **last**, after the other scripts, from an Administrator PowerShell started from your everyday account:

```powershell
.\06.Separate-Admin-Windows.ps1 -Report                 # see where you stand - changes nothing
.\06.Separate-Admin-Windows.ps1 -NewAdmin localadmin    # create localadmin, then demote you
```

1. Shows the plan and asks you to type `YES`.
2. Creates the local admin account (or reuses it). You type its password twice. It's set never to expire, because an expired password can't be used at a UAC prompt.
3. Checks the account is an enabled administrator and that its password really works.
4. Only then removes your account from Administrators. Any failed check stops before this point, leaving your account unchanged.

| Parameter | What it does |
|---|---|
| `-Run` | Does the steps above, asking for the admin account's name. Not needed when `-NewAdmin` is given. |
| `-NewAdmin NAME` | Name of the local admin account to create or reuse. |
| `-DemoteUser NAME` | The account to demote: a local name or `DOMAIN\name`. Default: the user signed in at the console, even if you started the Administrator window with another account. |
| `-Report` | Shows whether you're in Administrators and whether a separate admin account exists. Works from a normal (non-admin) PowerShell, so it works after you're demoted. |
| `-RestoreDefaults` | Makes `-DemoteUser` an administrator again. Run it from an Administrator PowerShell signed in as the admin account: `.\06.Separate-Admin-Windows.ps1 -RestoreDefaults -DemoteUser YOURNAME`. |

The admin account is never deleted automatically — remove it in Settings › Accounts if you no longer need it.

**Afterwards:**
- Sign out and back in to finish. Windows that are already elevated keep their rights until closed.
- UAC prompts ask for the admin account's name and password instead of just **Yes**.
- To run the Administrator scripts (01, 04, 05, 07), right-click PowerShell or Terminal › **Run as administrator** and sign in as the admin account.
- Only direct membership of Administrators is removed. If your account also gets admin rights through a group (for example a domain group added to Administrators), it keeps them, and `-Report` can't see that.

---

## 07.Setup-CyberTools-Windows.ps1 — cyber security tools (optional)

Installs tools picked from four menus: **Incident Response**, **OSINT**, **Security Testing** and **Desktop Bookmarks**. The same tools are used on all three platforms where possible. Run it before `06.Separate-Admin-Windows.ps1`, because many of the installs need admin rights.

```powershell
.\07.Setup-CyberTools-Windows.ps1 -Run           # choose tools from the menus
.\07.Setup-CyberTools-Windows.ps1 -InstallAll    # no menus - install every tool
.\07.Setup-CyberTools-Windows.ps1 -Report        # what's missing - changes nothing
```

| Parameter | What it does |
|---|---|
| `-Run` | Asks which tools you want, then installs them. |
| `-InstallAll` | Skips the menus and installs every tool in every category. |
| `-Report` | Shows which tools are installed. It checks **every tool in the catalog**, so ones you'd skip show up as missing too. |

**Menu keys:** `A` = all tools in the category, `S` or Enter = skip it, `Q` = quit without installing anything, or numbers such as `1,3`.

**Incident Response** — tools for collecting and analysing evidence:

- Velociraptor, osquery, Volatility 3, YARA, capa, oletools, Cutter, ClamAV, ExifTool, Nmap and Autopsy (built on The Sleuth Kit).
- The full Sysinternals Suite, all of Eric Zimmerman's tools, and NetworkMiner.
- Timelines and logs: Plaso (`log2timeline`), Hayabusa and Chainsaw (Windows event logs), Suricata (network traffic).
- Disks and files: bulk_extractor, TestDisk and PhotoRec, DB Browser for SQLite. For disk imaging, get FTK Imager from its maker, Exterro; it isn't in `winget`.
- Ghidra (reverse engineering) and MVT (checks phones for spyware; some features only work on Mac and Linux).
- CyberChef (decodes and untangles data; works offline from its Start menu shortcut), dnSpyEx (takes apart .NET programs) and System Informer (inspects running processes).
- Memory and malware: MemProcFS (browse a memory capture like a drive), YARA Forge rules (thousands of ready-made malware rules; scan with `yara-forge FILE`), Detect It Easy (identifies unknown files) and HxD (hex editor).
- Browser, email and documents: Hindsight (browser history), extract-msg (saved Outlook emails) and peepdf (suspicious PDFs).
- Collecting evidence: Acquire (from this PC or a disk image), Dissect (searches disk images, with `target-query` and `target-shell`) and PersistenceSniper (finds what malware set to start automatically).
- Microsoft 365, Entra and Azure: Microsoft-Extractor-Suite (collects logs) and Monkey365 (reviews settings). They run in PowerShell 7 (`pwsh`) and ask you to sign in.

**OSINT** (open-source intelligence) — tools for researching people, domains and websites from public sources:

- **People and accounts:** Sherlock and Maigret (find a username across sites), GHunt (Google accounts), Instaloader (Instagram posts and metadata).
- **Domains and infrastructure:** theHarvester (emails, names and hosts), Amass and Subfinder (subdomains), dnstwist (lookalike and phishing domains), Shodan (internet-connected devices), httpx (which web servers are live).
- **Websites:** gowitness (screenshots; needs Chrome or Chromium), waybackpack (Wayback Machine history), gallery-dl (images from many sites), Tor Browser.
- **Analysis:** Maltego (link analysis), Google Earth Pro (geolocation).
- **Accounts needed:** Maltego asks you to sign in. Shodan needs an API key (`shodan init KEY`), and GHunt needs a Google login (`ghunt login`); use a separate account, not your own.

**Security Testing** — tools for testing systems you own or have permission to test:

- **Web apps:** Burp Suite Community, ZAP, sqlmap (SQL injection), ffuf (hidden pages), SSLyze (TLS settings).
- **Vulnerabilities:** Nuclei, Trivy (containers and code).
- **Password recovery:** Hashcat.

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

- **Python tools, using `uv`:** Volatility 3 (`vol`), oletools (`olevba` and others), Plaso, MVT, sqlmap, SSLyze, Sherlock, Maigret, GHunt, theHarvester, dnstwist, Shodan, waybackpack, Instaloader, Hindsight, extract-msg, peepdf, Dissect and Acquire. `uv` is installed if it's missing, and so is Git for theHarvester.
- **Downloaded to `%LOCALAPPDATA%\Programs\cyber-tools`:** capa, Hayabusa, Chainsaw, CyberChef, bulk_extractor, Ghidra, Amass, Subfinder, httpx, gowitness, Nuclei, Hashcat, NetworkMiner, MemProcFS, the YARA Forge rules and the Zimmerman tools. Ghidra also installs Java 25, and Hashcat installs 7-Zip if it's missing. CyberChef, Ghidra, NetworkMiner, and the Hashcat and Zimmerman tools folders get Start menu shortcuts. Open a new terminal to use the command-line tools; a few, such as `EvtxECmd`, are in their own subfolder.
- **From the PowerShell Gallery, for PowerShell 7:** Microsoft-Extractor-Suite, Monkey365 and PersistenceSniper. PowerShell 7 is installed if it's missing.
- **From `winget`:** everything else.

**Good to know:**

- **Hayabusa and Chainsaw** come with their detection rules. Picking them again replaces their whole folder, so don't keep your own files in it.
- **Plaso** is held at its October 2026 release, because newer versions of the libraries it uses break it. `04.Update-Windows.ps1` won't move it.
- **MVT** needs known spyware indicators before its first check: run `mvt-ios download-iocs`.
- **Hashcat** has to be run from its own folder; open it from the Start menu shortcut.
- **MemProcFS** also installs Dokany, the driver that shows the capture as a drive; restart if it asks. Open a capture with `memprocfs -device FILE`.
- **Microsoft-Extractor-Suite** makes an `Output` folder wherever you are when you load it, so go to your case folder first, then run `Import-Module Microsoft-Extractor-Suite`.
- **YARA Forge** needs YARA, which is also in this menu.
- **Suricata** needs Npcap to capture live traffic; Nmap's installer includes it.
- **ClamAV** needs a `freshclam.conf` and a run of `freshclam` before its first scan.
- Antivirus software may flag some of these tools. Check before installing them on a work PC.
- `04.Update-Windows.ps1` updates the `winget` and `uv` tools. To update the downloaded ones and the PowerShell modules, pick them again in this script.
- Only scan or investigate systems and people you're authorised to.

---

## New-EdgeProfile.ps1 — Edge profiles

Opens Microsoft Edge once per profile name, creating a separate Edge profile for each. The defaults are Personal, School, ADM-CCE, ADM-TPM and ADM-Nativemode.

```powershell
.\New-EdgeProfile.ps1 -Run                        # the default list
.\New-EdgeProfile.ps1 -Profiles Work, Banking     # your own list
.\New-EdgeProfile.ps1 -Report                     # which profiles already exist - opens nothing
```

Each profile opens in its own Edge window; rename or customize them at `edge://settings/profiles`.

---

## Terminal/

Windows Terminal and PowerShell configuration — not run directly:

| File | What it is |
|---|---|
| `TermSetup.ps1` | Replaces Windows Terminal's settings folder with a link to `Apps\Terminal\Win` in your Proton Drive "My files" folder, so Terminal settings sync through Proton Drive. Run automatically by `01.Setup-Windows.ps1`; to run it yourself, use `.\TermSetup.ps1 -Run` (`-Report` shows whether it's already linked, changing nothing). On the first machine, where that folder doesn't exist in Proton Drive yet, your current settings are copied there first. On later machines, **that machine's own Terminal settings are replaced** by the synced ones. Proton Drive must be installed, signed in and syncing. |
| `settings.json`, `state.json`, `elevated-state.json`, `Microsoft_logo_azure.png` | Windows Terminal settings and assets. |
| `Microsoft.PowerShell_profile.ps1` | Prompt in the form `user@host\|HH:mm:ss\|MM/dd/yy C:\full\path >` (the same on all three platforms), folder and file colours to match `ls` on Mac and Fedora, and an `ls` that accepts Unix flags such as `ls -al`. Installed by `02.Configure-Windows.ps1`. It also loads the author's work tools from `C:\Tools` and `C:\CeiseData`, but only on machines where they exist. |
| `MyFunctions.ps1` | `Get-ExternalIP` (shows your public IP address). It also tries to load function files from a `Functions\` folder that isn't part of this repo, so those lines fail unless you provide the files. |

---

## Run directly from GitHub

Each line is a complete command: copy one and paste it into PowerShell. It always runs the latest version from the `main` branch. These scripts can change system settings and install software, so read a script before running it, and start with its `-Report` line where there is one. Add any other options from the sections above just before the closing `}`. If Windows says running scripts is disabled, see [Before you start](#before-you-start).

### 01.Setup-Windows.ps1

`-SkipPostInstallSteps` is needed because the last step uses `Terminal\TermSetup.ps1`, which this doesn't download. Run that separately, below. Renaming the PC needs an Administrator PowerShell.

```powershell
# Show what would change (changes nothing)
irm https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Windows/01.Setup-Windows.ps1 -OutFile ($f = "$env:TEMP\01.Setup-Windows.ps1"); if ($?) { & $f -Report -SkipPostInstallSteps }
# Run setup
irm https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Windows/01.Setup-Windows.ps1 -OutFile ($f = "$env:TEMP\01.Setup-Windows.ps1"); if ($?) { & $f -Run -SkipPostInstallSteps }
```

### 02.Configure-Windows.ps1

This one needs the files in `Terminal\`, so it downloads the whole repository to your temporary folder. Use PowerShell 7 (`pwsh`) to include the Terminal settings.

```powershell
# Show what would change (changes nothing)
irm https://github.com/zonal-coyote-9/configs-desktop/archive/refs/heads/main.zip -OutFile ($z = "$env:TEMP\configs-desktop.zip"); if ($?) { Expand-Archive $z $env:TEMP -Force; & "$env:TEMP\configs-desktop-main\Windows\02.Configure-Windows.ps1" -Report }
# Apply the settings
irm https://github.com/zonal-coyote-9/configs-desktop/archive/refs/heads/main.zip -OutFile ($z = "$env:TEMP\configs-desktop.zip"); if ($?) { Expand-Archive $z $env:TEMP -Force; & "$env:TEMP\configs-desktop-main\Windows\02.Configure-Windows.ps1" -Run }
```

### 04.Update-Windows.ps1

Run from an **Administrator** PowerShell.

```powershell
# Show pending updates (installs nothing)
irm https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Windows/04.Update-Windows.ps1 -OutFile ($f = "$env:TEMP\04.Update-Windows.ps1"); if ($?) { & $f -Report }
# Install updates
irm https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Windows/04.Update-Windows.ps1 -OutFile ($f = "$env:TEMP\04.Update-Windows.ps1"); if ($?) { & $f -Run }
```

### 05.Secure-Windows.ps1

Run from an **Administrator** PowerShell.

```powershell
# Show what would change (changes nothing)
irm https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Windows/05.Secure-Windows.ps1 -OutFile ($f = "$env:TEMP\05.Secure-Windows.ps1"); if ($?) { & $f -All -Report }
# Apply every standard category
irm https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Windows/05.Secure-Windows.ps1 -OutFile ($f = "$env:TEMP\05.Secure-Windows.ps1"); if ($?) { & $f -All }
```

### 06.Separate-Admin-Windows.ps1

```powershell
# Show where you stand (changes nothing)
irm https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Windows/06.Separate-Admin-Windows.ps1 -OutFile ($f = "$env:TEMP\06.Separate-Admin-Windows.ps1"); if ($?) { & $f -Report }
# Create the admin account, then demote yours - needs an Administrator PowerShell
irm https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Windows/06.Separate-Admin-Windows.ps1 -OutFile ($f = "$env:TEMP\06.Separate-Admin-Windows.ps1"); if ($?) { & $f -Run }
```

### 07.Setup-CyberTools-Windows.ps1

```powershell
# Show which tools are installed (changes nothing)
irm https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Windows/07.Setup-CyberTools-Windows.ps1 -OutFile ($f = "$env:TEMP\07.Setup-CyberTools-Windows.ps1"); if ($?) { & $f -Report }
# Choose tools and install them
irm https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Windows/07.Setup-CyberTools-Windows.ps1 -OutFile ($f = "$env:TEMP\07.Setup-CyberTools-Windows.ps1"); if ($?) { & $f -Run }
```

### New-EdgeProfile.ps1

```powershell
# Show which profiles exist (opens nothing)
irm https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Windows/New-EdgeProfile.ps1 -OutFile ($f = "$env:TEMP\New-EdgeProfile.ps1"); if ($?) { & $f -Report }
# Create the default profiles
irm https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Windows/New-EdgeProfile.ps1 -OutFile ($f = "$env:TEMP\New-EdgeProfile.ps1"); if ($?) { & $f -Run }
```

### Terminal/TermSetup.ps1

**Replaces the Windows Terminal settings folder.** Only run it once Proton Drive is installed, signed in and syncing.

```powershell
# Show whether the settings are already linked (changes nothing)
irm https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Windows/Terminal/TermSetup.ps1 -OutFile ($f = "$env:TEMP\TermSetup.ps1"); if ($?) { & $f -Report }
# Link the settings into Proton Drive
irm https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Windows/Terminal/TermSetup.ps1 -OutFile ($f = "$env:TEMP\TermSetup.ps1"); if ($?) { & $f -Run }
```

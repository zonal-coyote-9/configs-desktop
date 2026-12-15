# Fedora

Scripts for setting up, configuring, updating and hardening **Fedora Workstation (GNOME)**. They're numbered in the order you'd run them on a new machine:

| Step | Script | When to run it |
|---|---|---|
| 1 | [01.Setup-Fedora.sh](01.Setup-Fedora.sh) | Once, right after a fresh Fedora install |
| 2 | [02.Configure-Fedora.sh](02.Configure-Fedora.sh) | Once, after setup |
| 4 | [04.Update-Fedora.sh](04.Update-Fedora.sh) | Any time, for recurring updates |
| 5 | [05.Secure-Fedora.sh](05.Secure-Fedora.sh) | Any time after setup (optional) |
| 6 | [06.Separate-Admin-Fedora.sh](06.Separate-Admin-Fedora.sh) | Once, last (optional) |

## Requirements

- Fedora Workstation with GNOME and `dnf`.
- Run scripts 01, 02 and 04 as your **normal user** (they use `sudo` themselves where needed). Run 05 and 06 with `sudo`.
- Run 01 and 02 from a terminal **inside your GNOME session** — GNOME settings and extensions need it.
- All scripts are safe to re-run: steps that are already done are skipped or re-applied with the same result.

If a script won't run, make it executable first: `chmod +x *.sh`.

Running any script with no options just shows its help — nothing changes until you pass `--run` (or the script's own options).

Every script also has **`--report`**: it compares this machine with what the script would do and prints a table of each item's expected and current value, with the differences listed at the end. It changes nothing and doesn't prompt; for 01, 02 and 04 it doesn't need `sudo` either.

---

## 01.Setup-Fedora.sh — first-run setup

Gets a freshly installed Fedora system ready:

1. Sets the hostname (see `--machine-name` below).
2. Adds the RPM Fusion repositories (for codecs and drivers Fedora doesn't ship) and upgrades the whole system.
3. **Reboots if the upgrade needs it**, after a 10-second countdown (Ctrl+C cancels). Just run the script again afterwards — it picks up where it left off.
4. Asks which apps you want from a menu per category: Comms, Media, Office Apps, Utilities, Dev, Creative, Others and AI. This comes *after* the reboot check, so you only answer once. Everything after this runs unattended.
5. Switches Flatpak to Flathub and installs your picks (Flathub or `dnf`). VS Code comes from Microsoft's own repository; picking Wireshark also adds you to the `wireshark` group so you can capture packets.
6. Always installs: git and archive tools (7-Zip, unrar), Microsoft core fonts, AppImage support, AMD graphics drivers with hardware video acceleration, full multimedia codecs, GNOME Tweaks and a set of GNOME extensions (Dash to Panel, Blur my Shell, Just Perfection, Bluetooth Battery Meter, Background Logo).

```bash
./01.Setup-Fedora.sh --run                              # asks for everything
./01.Setup-Fedora.sh --install-all                      # no app menus - install every app
./01.Setup-Fedora.sh --machine-name dev-laptop --install-all   # no prompts except sudo's password
./01.Setup-Fedora.sh --report                           # what's missing - changes nothing
```

| Option | What it does |
|---|---|
| `--run` | Runs setup, asking for anything not given on the command line. Not needed when `--machine-name` or `--install-all` is given. |
| `--machine-name NAME` | Hostname to set. Without it you're asked every run — passing it saves answering again after the mid-setup reboot. The "pretty" name is used as typed; the system hostname gets a cleaned-up version (`Tim's Laptop` → `tims-laptop`). |
| `--install-all` | Skips the app menus and installs every app in every category. |
| `--report` | Checks the hostname, RPM Fusion, pending updates, Flathub, **every app in the catalog** (there are no menus in a report, so apps you'd skip show up as missing too), the codec/driver/font packages and the GNOME extensions. Add `--machine-name` to check a specific hostname. |

**Menu keys:** `A` = all apps in the category, `S` or Enter = skip it, `Q` = quit, or numbers such as `1,3`.

**About the AI menu:** Claude and ChatGPT have no official Linux desktop apps, so choosing them adds an app-grid icon that opens claude.ai / chatgpt.com in your browser. Claude Code is installed properly, with Anthropic's official installer.

> The Adobe Acrobat Reader Flatpak wraps Adobe's Linux app, which hasn't been updated since 2013. GNOME's built-in document viewer is a maintained alternative.

When it finishes, run `02.Configure-Fedora.sh --run`, then log out and back in so extensions and group changes take effect.

---

## 02.Configure-Fedora.sh — preference settings

Applies preferences for your account:

- Minimize/maximize buttons on windows.
- 24-hour clock in the top bar and in file-picker dialogs.
- 90% opacity and the **One Half Dark** palette for the default Ptyxis terminal profile. Close and reopen Ptyxis to see the palette.
- The shell prompt shared with the Mac and Windows setups, `user@host|HH:MM:SS|MM/DD/YY /full/path $`, plus `ls` colours that match the Mac. It's installed as `~/.bashrc.d/prompt.sh`; your `~/.bashrc` isn't replaced.
- Stops GNOME Software starting in the background at every login (updates are handled by `04.Update-Fedora.sh`).
- **AirPlay speaker discovery**, so AirPlay speakers on your network appear in Sound settings. This is permanent (it survives reboots). On Fedora 43 and later it uses Fedora's `pipewire-config-raop` package; on older releases it writes the same setting to `~/.config/pipewire/`. The audio services restart once, so sound drops for about a second.

- **Folder redirection (optional):** moves Desktop, Documents and Downloads into OneDrive and leaves symlinks behind, the same way as the Mac script's `--cloudstorage`.

```bash
./02.Configure-Fedora.sh --run                       # asks whether to redirect folders (Enter = no)
./02.Configure-Fedora.sh --cloudstorage OneDrive     # redirect into OneDrive without asking
./02.Configure-Fedora.sh --cloudstorage None         # skip redirection without asking
./02.Configure-Fedora.sh --report                    # which settings would change - changes nothing
```

| Option | What it does |
|---|---|
| `--run` | Applies the settings, asking about folder redirection. Not needed when `--cloudstorage` is given. |
| `--cloudstorage NAME` | `'OneDrive'` or `'None'`. Case and spacing don't matter. Also accepted as `--cloud-storage`. |
| `--report` | Compares every setting and installed file with what the script would set. Folder redirection is only compared when you also give `--cloudstorage OneDrive`. |

It refuses to run as root or outside a desktop session, with an explanation.

**About folder redirection:**
- OneDrive is the only choice here: OneDrive, Proton Drive and iCloud Drive have no official Linux apps. It uses `onedrive`, a community OneDrive client that Fedora packages in its own repositories. `01.Setup-Fedora.sh` offers it under Utilities.
- Set the client up first: run `onedrive` once and follow its sign-in steps, then start background syncing with `systemctl --user enable --now onedrive`. Until you've signed in, redirection is skipped with a message.
- The client keeps a full copy of your OneDrive on disk; it doesn't download files only when you open them, as Windows and the Mac do. If your OneDrive is large, limit what syncs with the client's `sync_list` file before the first sync.
- It uses the same layout as the Mac and Windows: `Desktop`, `Documents`, and `Documents/Downloads` in the cloud. A custom `sync_dir` in `~/.config/onedrive/config` is respected.
- A file that already exists in the cloud folder is never overwritten. If anything can't be moved, that folder stays where it is, with those files still inside.

---

## 04.Update-Fedora.sh — recurring updates

Updates everything in one go:

1. System packages (`dnf update`).
2. Flatpak apps.
3. Device firmware (`fwupdmgr`) — this step may ask you to confirm.
4. Cleans the package cache and removes packages nothing needs any more.

```bash
./04.Update-Fedora.sh --run
./04.Update-Fedora.sh --report    # pending updates, orphaned packages, reboot needed - changes nothing
```

> **Reboots immediately, without a countdown,** if the updates need it — save your work first.

---

## 05.Secure-Fedora.sh — security hardening (optional)

Applies reversible security settings in independent categories. Must be run with `sudo`. Each category has three modes:

- **Harden** (default): applies the settings.
- **`--report`**: changes nothing; prints a table of each setting's expected and actual value, with mismatches listed at the end.
- **`--restore-defaults`**: puts the selected categories back to Fedora's out-of-box settings.

```bash
sudo ./05.Secure-Fedora.sh --all --report     # see what would change - start here
sudo ./05.Secure-Fedora.sh --all              # apply every standard category
sudo ./05.Secure-Fedora.sh --firewall --ssh --sudo --selinux
sudo ./05.Secure-Fedora.sh --ssh --sudo --restore-defaults
sudo ./05.Secure-Fedora.sh --help             # full reference
```

| Category | What hardening does |
|---|---|
| `--firewall` | firewalld on, dropped packets logged. Warns if the default zone is "trusted". |
| `--selinux` | SELinux set to Enforcing. Also reports whether Secure Boot and kernel lockdown are on (they can only be turned on in the PC's UEFI settings). |
| `--luks` | Reports whether the disk is encrypted. It can't be turned on after install — reinstall with "Encrypt my data" ticked. |
| `--ssh` | Turns the SSH server off. With `--keep-ssh`, keeps it on but hardened: no root login, key-only sign-in if keys are set up (add `--keep-password-auth` to keep passwords). |
| `--network-discovery` | Turns off Avahi/mDNS and LLMNR network discovery. |
| `--sudo` | sudo always asks for your password and logs every command to `/var/log/sudo.log`. |
| `--services` | Disables rarely needed network services (rpcbind, NFS server, telnet, Samba, GNOME Remote Desktop) and automatic adding of network printers (cups-browsed). Removes telnet, TFTP, SNMP and FTP servers if installed. |
| `--lockscreen` | 10-minute idle lock, no automounting of USB drives and no notifications on the lock screen (locked so users can't change them), automatic login off. The login screen asks for your user name instead of listing accounts. |
| `--audit` | Installs and enables `auditd`, with rules watching account files, sudo configuration, logins and privileged commands, plus the RHEL 9 STIG's rules for kernel modules, mounts, permission changes, failed file access and time changes. Audit log files raised to 32 MB. |
| `--credential-hardening` | Passwords must be 14+ characters with 3 of 4 character types and can't repeat any of your last 10; 15-minute lockout after 10 wrong attempts. |
| `--attack-surface-extras` | Kernel and network hardening settings (including the RHEL 9 STIG's: no source routing or ICMP redirects, unprivileged BPF and kexec off), core dumps off, rare filesystems blocked, Ctrl+Alt+Del reboot disabled. Restore takes full effect after a reboot. |
| `--privacy` | Turns off automatic crash reporting, network connectivity checks, recent-files tracking and dnf's weekly anonymous "count me" ping (Fedora 41+). |
| `--auto-update` | Installs security updates automatically every day (never reboots by itself). |
| `--firefox` | Firefox privacy policies: telemetry off, third-party cookies blocked, local IP address hidden from WebRTC, DNS-over-HTTPS on (except `nativehome.net`, so home lab names keep working), TLS 1.2 minimum, pop-up blocker locked on. |
| `--sysmon` | Installs Microsoft's Sysmon for Linux with a standard baseline configuration (downloads from Microsoft/GitHub). |
| `--dnf-update` / `--flatpak-update` | Installs pending updates. `--report` shows how many are pending. |

**Opt-in categories** — not included in `--all`; you must name them:

| Category | What it does |
|---|---|
| `--encrypted-dns` | Sends all DNS lookups encrypted (DNS-over-TLS) to Quad9. Your network's own domain, e.g. `nativehome.net`, still uses its DNS server. **Reconnect to the network (or restart) to apply fully.** |
| `--privacy-strict` | Turns off location services and blocks the webcam — **breaks Zoom, Teams and other video apps** until restored. |
| `--firefox-strict` | Stricter Firefox policies, including HTTPS-only mode, which **breaks plain-HTTP sites**, and no site requests for your location. |

---

## 06.Separate-Admin-Fedora.sh — separate admin account (optional)

Moves your everyday account to a standard (non-admin) account, with a separate account for admin tasks. Run it **last**, after the other scripts (01 and 02 need your account to have `sudo`), from your everyday account:

```bash
./06.Separate-Admin-Fedora.sh --report                      # see where you stand - changes nothing
sudo ./06.Separate-Admin-Fedora.sh --new-admin localadmin   # create localadmin, then demote you
```

1. Shows the plan and asks you to type `YES`.
2. Creates the admin account in the `wheel` group (or reuses it). You set its password with `passwd`, typed twice; if that fails, the half-created account is removed again.
3. Checks the account has a password and that sudo really gives it full rights.
4. Only then removes your account from `wheel`. Any failed check stops before this point, leaving your account unchanged. It also warns if a sudoers rule still gives your account full rights.

| Option | What it does |
|---|---|
| `--run` | Does the steps above, asking for the admin account's name. Not needed when `--new-admin` is given. |
| `--new-admin NAME` | Name of the admin account to create or reuse. |
| `--demote-user NAME` | The account to demote. Default: the user who ran `sudo`. |
| `--report` | Shows whether you're in `wheel` and whether a separate admin account exists. Doesn't need `sudo`, so it works after you're demoted. |
| `--restore-defaults` | Puts `--demote-user` back in `wheel`. Run it from the admin account (`su localadmin` in a terminal): `sudo ./06.Separate-Admin-Fedora.sh --restore-defaults --demote-user YOURNAME`. |

The admin account is never deleted automatically — remove it with `sudo userdel -r NAME` if you no longer need it.

**Afterwards:**
- Log out and back in to finish. Terminals that are already open keep `sudo` until you do.
- GNOME's admin prompts (Software updates, Settings) ask for the admin account's password.
- `sudo` no longer works from your account. For admin work in a terminal, run `su localadmin` first, then `sudo` — that's also how to run `04.Update-Fedora.sh` and `05.Secure-Fedora.sh`.

---

## Terminal/

Terminal files installed by `02.Configure-Fedora.sh` — not run directly:

| File | What it is |
|---|---|
| `prompt.sh` | The shared prompt and `ls` colours. Installed to `~/.bashrc.d/`. |
| `One Half Dark.palette` | The shared colour scheme as a Ptyxis palette. Installed to `~/.local/share/org.gnome.Ptyxis/palettes/`. |

---

## Run directly from GitHub

These commands download the latest version from the `main` branch to `/tmp` and run it. Run only the command for the script you want. Review a script before running it; these scripts can change system settings and install software. `02.Configure-Fedora.sh` run this way skips the prompt and palette, because those files live in `Terminal/` — clone the repository to get them.

```bash
curl -fsSL -o /tmp/01.Setup-Fedora.sh https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/01.Setup-Fedora.sh && bash /tmp/01.Setup-Fedora.sh --run
curl -fsSL -o /tmp/02.Configure-Fedora.sh https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/02.Configure-Fedora.sh && bash /tmp/02.Configure-Fedora.sh --run
curl -fsSL -o /tmp/04.Update-Fedora.sh https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/04.Update-Fedora.sh && bash /tmp/04.Update-Fedora.sh --run
curl -fsSL -o /tmp/05.Secure-Fedora.sh https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/05.Secure-Fedora.sh && sudo bash /tmp/05.Secure-Fedora.sh --all --report
curl -fsSL -o /tmp/06.Separate-Admin-Fedora.sh https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Fedora/06.Separate-Admin-Fedora.sh && bash /tmp/06.Separate-Admin-Fedora.sh --report
```

# Functions

Python command-line utilities — not part of machine setup; use them whenever they're handy. Install them once and each one becomes a command you can run from any folder. They work on Windows, Mac and Linux.

| Command | Script | What it does |
|---|---|---|
| `genpass` | [generate_password.py](generate_password.py) | Generates strong passwords, random or word-based, with a strength estimate |
| `genuser` | [generate_username.py](generate_username.py) | Generates random usernames, or military-style operation names |
| `convert-to-jpeg` | [convert_to_jpeg.py](convert_to_jpeg.py) | Converts HEIC/HEIF and other images to JPEG |
| `group-downloads` | [group_downloads.py](group_downloads.py) | Sorts a Downloads folder into category subfolders |
| `group-photos` | [group_photos.py](group_photos.py) | Moves photos into Year/Month folders |
| `group-screenshots` | [group_screenshots.py](group_screenshots.py) | Moves screenshots into Year/Month folders |

## Install

The commands are installed with [uv](https://docs.astral.sh/uv/), which keeps them and the packages they need in their own environment. You don't need to clone this repo.

1. Install uv and Git, if you don't have them:

   | System | Command |
   |---|---|
   | Mac | `brew install uv git` |
   | Fedora | `sudo dnf install uv git` |
   | Windows | `winget install astral-sh.uv` then `winget install Git.Git` |

2. Install the commands (the same on every system):

   ```bash
   uv tool install "git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions"
   ```

3. If your terminal can't find the commands, run `uv tool update-shell` and open a new terminal.

All six commands are installed together as one package, `desktop-functions`.

## Run

Type a command from any folder. Every command supports `--help`:

```bash
genpass                     # interactive password menu
genuser --non-interactive   # print one username
group-downloads --help      # show the options
```

The four commands that move, rename or write files also take **`--report`**: it lists each file with where it is now and where it would go (or what it would become), and flags any file that would land on top of one with the same name. Nothing is moved or written. Running `--report` first is worth it: when a file with the same name is already there, the move overwrites it on Mac and Linux, and fails on Windows.

## Update

```bash
uv tool upgrade desktop-functions     # get the latest version from the main branch
uv tool list                          # show what is installed
uv tool uninstall desktop-functions   # remove all six commands
```

## Work on the scripts

To have the commands run from your own clone, install it in editable mode from the root of the repo. Changes to the scripts then take effect immediately:

```bash
uv tool install --force --editable ./Functions
```

An editable install follows your clone, so update it with `git pull` rather than `uv tool upgrade`. Rerun the install command if `pyproject.toml` changes. To go back to the GitHub version, rerun the command from [Install](#install) with `--force` after `uv tool install`.

You can also run a script without installing anything, e.g. `python3 generate_password.py` (`python` on Windows). For `convert_to_jpeg.py`, first run `pip install pillow pillow-heif`.

---

## genpass — password generator

Run it with no options for an interactive menu, where you can change settings and see new passwords live. It also shows a strength rating and roughly how long the password would take to crack.

Two modes:
- **Memorable** (default): random words with numbers, e.g. `Banjo6-Reprogram5-Clambake2`. Words come from a list of about 2,080.
- **Random**: random letters, numbers and symbols, e.g. `k#9Lp2!xQm@7...`.

```bash
genpass                                              # interactive menu
genpass --non-interactive                            # one memorable password
genpass --non-interactive --mode Random --length 24 --count 5
genpass --non-interactive --word-count 4 --separator Dots --substitutions
```

| Option | What it does | Default |
|---|---|---|
| `--non-interactive` | Print the result(s) and exit, instead of opening the menu. | off |
| `--mode` | `Memorable` or `Random`. | `Memorable` |
| `--count N` | How many passwords to print. | 1 |
| `--word-count N` | Memorable: number of words (1–8). | 5 |
| `--length N` | Random: number of characters (6–64). | 16 |
| `--separator` | Memorable: `Hyphens`, `Underscores`, `Dots`, `Spaces` or `None`. | `Hyphens` |
| `--substitutions` | Memorable: swap letters for lookalikes (`e`→`3`, `a`→`@`...). | off |
| `--no-uppercase` | Random: no capital letters. Memorable: don't capitalize words. | uppercase on |
| `--no-numbers` | No digits. | numbers on |
| `--no-symbols` | Random: no symbols. | symbols on |

---

## genuser — username generator

Builds usernames from random adjectives, nouns, verbs and first names, e.g. `clever-falcon-races`. A **Military** mode makes operation names like `Operation Crimson-Falcon` (or `Operation Crimson Falcon` with `--separator Spaces`). Run with no options for an interactive menu.

```bash
genuser                                              # interactive menu
genuser --non-interactive --count 5
genuser --non-interactive --word-count 3 --separator Underscores --numbers --count 5
genuser --non-interactive --mode Military --word-count 2 --separator Spaces --count 5
genuser --non-interactive --word-types Names Nouns --capitalize
```

| Option | What it does | Default |
|---|---|---|
| `--non-interactive` | Print the result(s) and exit, instead of opening the menu. | off |
| `--mode` | `Standard` or `Military`. | `Standard` |
| `--count N` | How many usernames to print. | 1 |
| `--word-count N` | Number of words (1–5). | 2 |
| `--separator` | `Hyphens`, `Underscores`, `Dots`, `Spaces` or `None`. | `Hyphens` |
| `--numbers` | Add a random number (0–99) at the end. | off |
| `--capitalize` | Capitalize each word (Military names are always capitalized). | off |
| `--leetspeak` | Swap letters for lookalike numbers (`a`→`4`, `e`→`3`...). | off |
| `--word-types` | Standard: which word lists to use — any of `Adjectives`, `Nouns`, `Verbs`, `Names`. Words are taken from them in turn. | Adjectives Nouns Verbs |

---

## convert-to-jpeg — convert images to JPEG

Converts images (such as iPhone HEIC photos) to JPEG. The originals are kept; the JPEG is saved next to each one.

```bash
convert-to-jpeg IMG_0001.HEIC
convert-to-jpeg *.HEIC -r      # IMG_0001.jpg instead of IMG_0001.HEIC.jpg
convert-to-jpeg * -f -r        # also fix JPEGs with the wrong extension
convert-to-jpeg * -f -r --report   # what would be converted or renamed - writes nothing
```

| Option | What it does |
|---|---|
| `-r`, `--remove-original-extension` | Name the output `photo.jpg` rather than `photo.HEIC.jpg`. |
| `-f`, `--fix-extension-if-jpeg` | If a file is already a JPEG but named something else (e.g. `.png`), rename it to `.jpg` instead of converting. |
| `--report` | List what would happen to each file, without converting or renaming anything. |

Files that aren't images are reported as `[Unsupported]` and skipped.

---

## group-downloads — sort Downloads into folders

Moves each file in a `Downloads` folder into a subfolder by type:

| Folder | File types |
|---|---|
| Images | jpg, jpeg, png, gif, bmp |
| Installers | exe, dmg, app |
| Isos | iso |
| Music | mp3, wav, aac, flac, ogg |
| Videos | mp4, avi, mov, mkv, wmv |
| Docs | pdf, txt, doc, docx |
| other | everything else |

Pass the folder that **contains** `Downloads` — usually your home folder:

```bash
group-downloads ~           # sorts ~/Downloads
group-downloads ~ --report  # where each file would go - moves nothing
```

Only files directly in `Downloads` are moved; existing subfolders are left alone.

---

## group-photos — sort photos by date

Moves every file in a folder into `Year/Month` folders (e.g. `2026/09`), based on each file's last-modified date. That date is used because for synced photos the creation date is just the sync date.

```bash
group-photos ~/Pictures/Unsorted ~/Pictures/Sorted
group-photos ~/Pictures/Unsorted ~/Pictures/Sorted --report   # moves nothing
```

The first folder is the source, the second is where the `Year/Month` folders go (they can be the same folder). Only files directly in the source folder are moved.

---

## group-screenshots — sort screenshots by date

Moves screenshots (png, jpg, jpeg, bmp) into `Year/Month` folders (e.g. `2026/09`) inside the same folder, based on each file's last-modified date. Unlike `group-photos`, it also picks up screenshots in subfolders.

```bash
group-screenshots                       # sorts ~/Pictures/Screenshots
group-screenshots ~/Desktop/Screens     # or any folder
group-screenshots --report              # where each screenshot would go - moves nothing
```

---

## Run directly from GitHub

To try a command without installing it, use `uvx`, which comes with uv. It needs uv and Git (see [Install](#install)) and works the same on Mac, Linux and Windows. Each line is a complete command; add any other options from the sections above to the end. Read a script before running it.

`uvx` keeps a copy after the first run. Add `--refresh` straight after `uvx` to get the latest version.

### genpass

```bash
# Interactive menu
uvx --from "git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions" genpass
# Print one password
uvx --from "git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions" genpass --non-interactive
```

### genuser

```bash
# Interactive menu
uvx --from "git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions" genuser
# Print five usernames
uvx --from "git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions" genuser --non-interactive --count 5
```

### convert-to-jpeg

```bash
# Convert a photo
uvx --from "git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions" convert-to-jpeg IMG_0001.HEIC
```

### group-downloads

```bash
# Show where each file would go (moves nothing)
uvx --from "git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions" group-downloads ~ --report
# Sort your Downloads folder
uvx --from "git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions" group-downloads ~
```

### group-photos

```bash
# Show where each photo would go (moves nothing)
uvx --from "git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions" group-photos ~/Pictures/Unsorted ~/Pictures/Sorted --report
# Sort the photos
uvx --from "git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions" group-photos ~/Pictures/Unsorted ~/Pictures/Sorted
```

### group-screenshots

```bash
# Show where each screenshot would go (moves nothing)
uvx --from "git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions" group-screenshots --report
# Sort ~/Pictures/Screenshots
uvx --from "git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions" group-screenshots
```

### Without uv (Mac and Linux)

These need only Python 3. `convert_to_jpeg.py` isn't listed because it also needs the Pillow packages.

```bash
# genpass
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Functions/generate_password.py) --non-interactive
# genuser
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Functions/generate_username.py) --non-interactive
# group-downloads
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Functions/group_downloads.py) ~ --report
# group-photos
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Functions/group_photos.py) ~/Pictures/Unsorted ~/Pictures/Sorted --report
# group-screenshots
python3 <(curl -fsSL https://raw.githubusercontent.com/zonal-coyote-9/configs-desktop/main/Functions/group_screenshots.py) --report
```

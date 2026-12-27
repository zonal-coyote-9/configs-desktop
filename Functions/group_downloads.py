#!/usr/bin/env python3
"""Sort files in a Downloads folder into category subfolders by extension."""

import argparse
import shutil
import sys
from pathlib import Path

CATEGORY_EXTENSIONS = {
    "Images": (".jpg", ".jpeg", ".png", ".gif", ".bmp"),
    "Installers": (".exe", ".dmg", ".app"),
    "Isos": (".iso",),
    "Music": (".mp3", ".wav", ".aac", ".flac", ".ogg"),
    "Videos": (".mp4", ".avi", ".mov", ".mkv", ".wmv"),
    "Docs": (".pdf", ".txt", ".doc", ".docx"),
}
OTHER_CATEGORY = "other"


def category_for(path):
    extension = path.suffix.lower()
    for name, extensions in CATEGORY_EXTENSIONS.items():
        if extension in extensions:
            return name
    return OTHER_CATEGORY


def group_downloads(folder_path, report=False):
    downloads = Path(folder_path) / "Downloads"

    if not downloads.is_dir():
        print(f"Error: Downloads folder does not exist: {downloads}", file=sys.stderr)
        return

    files = [p for p in downloads.iterdir() if p.is_file()]
    plan = [(path, downloads / category_for(path) / path.name) for path in files]

    if report:
        print_plan(plan, downloads)
        return

    for category in (*CATEGORY_EXTENSIONS, OTHER_CATEGORY):
        (downloads / category).mkdir(parents=True, exist_ok=True)

    for path, destination in plan:
        try:
            shutil.move(str(path), str(destination))
            print(f"Moved: {path.name} -> {destination.parent.name}")
        except OSError as e:
            print(f"Error moving file: {path} - {e}", file=sys.stderr)

    print("Sorting completed!")


def print_plan(plan, base):
    """Report mode: one row per file - where it is now, where it would go, and whether
    anything is in the way. Nothing is moved."""
    rows = []
    for source, destination in plan:
        if source.parent == destination.parent:
            status = "OK (already there)"
        elif destination.exists():
            status = "CONFLICT (a file with that name is already there)"
        else:
            status = "MOVE"
        rows.append((source.name, str(source.parent.relative_to(base)) if source.parent != base else ".",
                     str(destination.parent.relative_to(base)), status))
    if not rows:
        print("Nothing to move.")
        return
    headers = ("File", "Found in", "Expected in", "Status")
    widths = [max(len(h), *(len(r[i]) for r in rows)) for i, h in enumerate(headers)]
    for row in [headers, tuple("-" * w for w in widths), *rows]:
        print("  ".join(c.ljust(w) for c, w in zip(row, widths)).rstrip())
    moves = sum(1 for r in rows if r[3] != "OK (already there)")
    conflicts = sum(1 for r in rows if r[3].startswith("CONFLICT"))
    print(f"\n{moves} file(s) would move" + (f", {conflicts} onto an existing file" if conflicts else "") + ".")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder_path", help="Folder containing the Downloads directory to sort")
    parser.add_argument("--report", action="store_true",
                        help="List where each file would go, without moving anything.")
    args = parser.parse_args()

    group_downloads(args.folder_path, args.report)


if __name__ == "__main__":
    main()

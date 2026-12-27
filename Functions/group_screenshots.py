#!/usr/bin/env python3
"""Move screenshots into Year/Month folders based on their last-modified date."""

import argparse
import shutil
import sys
from datetime import datetime
from pathlib import Path

DEFAULT_SOURCE_FOLDER = Path.home() / "Pictures" / "Screenshots"
IMAGE_EXTENSIONS = (".png", ".jpg", ".jpeg", ".bmp")


def group_screenshots(source_folder=DEFAULT_SOURCE_FOLDER, image_extensions=IMAGE_EXTENSIONS, report=False):
    source = Path(source_folder)

    if not source.is_dir():
        print(f"Error: Source folder does not exist: {source}", file=sys.stderr)
        return

    # Collect the full file list up front so moving files doesn't affect the scan in progress.
    files = [p for p in source.rglob("*") if p.is_file() and p.suffix.lower() in image_extensions]

    def month_folder(path):
        modified = datetime.fromtimestamp(path.stat().st_mtime)
        return source / str(modified.year) / f"{modified.month:02d}"

    if report:
        print_plan([(path, month_folder(path) / path.name) for path in files], source)
        return

    for path in files:
        try:
            dest_folder = month_folder(path)
            dest_folder.mkdir(parents=True, exist_ok=True)

            shutil.move(str(path), str(dest_folder / path.name))
            print(f"Moved: {path.name} -> {dest_folder.parent.name}/{dest_folder.name}")
        except OSError as e:
            print(f"Error moving file: {path} - {e}", file=sys.stderr)

    print("Organization complete!")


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
    parser.add_argument(
        "source_folder",
        nargs="?",
        default=DEFAULT_SOURCE_FOLDER,
        help=f"Folder to organize (default: {DEFAULT_SOURCE_FOLDER})",
    )
    parser.add_argument("--report", action="store_true",
                        help="List where each screenshot would go, without moving anything.")
    args = parser.parse_args()

    group_screenshots(args.source_folder, report=args.report)


if __name__ == "__main__":
    main()

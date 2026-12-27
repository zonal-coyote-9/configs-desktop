#!/usr/bin/env python3
"""Move photos into Year/Month folders based on their last-modified date."""

import argparse
import shutil
import sys
from datetime import datetime
from pathlib import Path

def month_folder(path, root):
    # Uses last-modified time since these are synced files; creation time would be the sync date.
    modified = datetime.fromtimestamp(path.stat().st_mtime)
    return root / str(modified.year) / f"{modified.month:02d}"


def group_photos(source_folder, target_folder, report=False):
    source = Path(source_folder)
    target = Path(target_folder)

    if not source.is_dir():
        print(f"Error: Source folder does not exist: {source}", file=sys.stderr)
        return

    # Collect the full file list up front so moving files doesn't affect the scan in progress.
    files = [p for p in source.iterdir() if p.is_file()]

    if report:
        print(f"Source: {source}\nTarget: {target}\n")
        print_plan([(path, month_folder(path, target) / path.name) for path in files], source, target=target)
        return

    for path in files:
        try:
            dest_folder = month_folder(path, target)
            dest_folder.mkdir(parents=True, exist_ok=True)

            shutil.move(str(path), str(dest_folder / path.name))
            print(f"Moved: {path.name} -> {dest_folder.parent.name}/{dest_folder.name}")
        except OSError as e:
            print(f"Error moving file: {path} - {e}", file=sys.stderr)

    print("Organization complete!")


def print_plan(plan, base, target=None):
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
        target_base = target or base
        rows.append((source.name, str(source.parent.relative_to(base)) if source.parent != base else ".",
                     str(destination.parent.relative_to(target_base)), status))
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
    parser.add_argument("source_folder", help="Folder to sort from")
    parser.add_argument("target_folder", help="Folder to sort into")
    parser.add_argument("--report", action="store_true",
                        help="List where each photo would go, without moving anything.")
    args = parser.parse_args()

    group_photos(args.source_folder, args.target_folder, args.report)


if __name__ == "__main__":
    main()

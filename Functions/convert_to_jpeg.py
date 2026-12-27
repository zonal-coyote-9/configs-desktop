#!/usr/bin/env python3
"""Convert HEIC/HEIF (and other Pillow-supported) image files to JPEG.

Requires: pip install pillow pillow-heif
"""

import argparse
from pathlib import Path

from PIL import Image, UnidentifiedImageError
from pillow_heif import register_heif_opener

register_heif_opener()


def output_path_for(path, remove_original_extension):
    output_name = path.stem + ".jpg" if remove_original_extension else path.name + ".jpg"
    return path.parent / output_name


def report_conversions(files, fix_extension_if_jpeg=False, remove_original_extension=False):
    """What convert_to_jpeg would do to each file, without writing or renaming anything."""
    rows = []
    for file in files:
        path = Path(file)
        try:
            with Image.open(path) as image:  # reads the header only
                image_format = image.format
        except (UnidentifiedImageError, OSError):
            rows.append((path.name, "unsupported", "-", "SKIP"))
            continue

        if image_format == "JPEG":
            if fix_extension_if_jpeg and path.suffix.lower() not in (".jpg", ".jpeg"):
                new_path = path.with_suffix(".jpg")
                status = "CONFLICT (would overwrite)" if new_path.exists() else "RENAME"
                rows.append((path.name, "JPEG", new_path.name, status))
            else:
                rows.append((path.name, "JPEG", path.name, "OK (already JPEG)"))
            continue

        output_path = output_path_for(path, remove_original_extension)
        status = "CONFLICT (would overwrite)" if output_path.exists() else "CONVERT"
        rows.append((path.name, image_format or "unknown", output_path.name, status))

    headers = ("File", "Found format", "Expected file", "Status")
    widths = [max(len(h), *(len(r[i]) for r in rows)) for i, h in enumerate(headers)]
    for row in [headers, tuple("-" * w for w in widths), *rows]:
        print("  ".join(c.ljust(w) for c, w in zip(row, widths)).rstrip())
    changes = sum(1 for r in rows if r[3] in ("CONVERT", "RENAME") or r[3].startswith("CONFLICT"))
    conflicts = sum(1 for r in rows if r[3].startswith("CONFLICT"))
    print(f"\n{changes} file(s) would be converted or renamed" + (f", {conflicts} over an existing file" if conflicts else "") + ".")


def convert_to_jpeg(files, fix_extension_if_jpeg=False, remove_original_extension=False):
    for file in files:
        path = Path(file)
        print(path.name, end="")

        try:
            image = Image.open(path)
            image.load()
        except (UnidentifiedImageError, OSError):
            print(" [Unsupported]")
            continue

        if image.format == "JPEG":
            if fix_extension_if_jpeg and path.suffix.lower() not in (".jpg", ".jpeg"):
                new_path = path.with_suffix(".jpg")
                path.rename(new_path)
                print(f" => {new_path.name}")
            else:
                print(" [Already JPEG]")
            continue

        output_path = output_path_for(path, remove_original_extension)
        output_name = output_path.name

        try:
            image.convert("RGB").save(output_path, "JPEG")
            print(f" -> {output_name}")
        except OSError as e:
            print(f" [Error: {e}]")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", nargs="+", help="Image file(s) to convert to JPEG")
    parser.add_argument(
        "-f", "--fix-extension-if-jpeg",
        action="store_true",
        help="Fix extension of JPEG files without the .jpg extension",
    )
    parser.add_argument(
        "-r", "--remove-original-extension",
        action="store_true",
        help="Remove existing extension of non-JPEG files before adding .jpg",
    )
    parser.add_argument(
        "--report",
        action="store_true",
        help="List what would be converted or renamed, without writing anything",
    )
    args = parser.parse_args()

    if args.report:
        report_conversions(args.files, args.fix_extension_if_jpeg, args.remove_original_extension)
    else:
        convert_to_jpeg(args.files, args.fix_extension_if_jpeg, args.remove_original_extension)


if __name__ == "__main__":
    main()

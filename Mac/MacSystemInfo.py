#!/usr/bin/env python3
import argparse
import subprocess
import sys

DATA_TYPES = [
    "SPHardwareDataType",
    "SPSoftwareDataType",
    "SPStorageDataType",
    "SPPowerDataType",
    "SPDisplaysDataType",
]


def normalize_switches(parser, argv):
    """Accept PowerShell-style switches too, so the same ones work on every platform:
    -InstallAll, -installall and --Install-All all mean --install-all."""
    known = {o.replace("-", "").lower(): o for o in parser._option_string_actions if o.startswith("--")}
    result = []
    for arg in argv:
        name, equals, value = arg.partition("=")
        option = known.get(name.replace("-", "").lower()) if name.startswith("-") else None
        result.append(option + equals + value if option else arg)
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Prints hardware, software, storage, power and display "
                                                 "info via system_profiler. Run with no options to show this help.")
    parser.add_argument("--run", action="store_true", help="Print the system information.")
    if not parser.parse_args(normalize_switches(parser, sys.argv[1:])).run:
        parser.print_help()
        raise SystemExit(0)

    for data_type in DATA_TYPES:
        subprocess.run(["system_profiler", data_type])
